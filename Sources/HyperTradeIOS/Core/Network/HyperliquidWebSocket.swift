import Foundation

public enum HyperliquidWSEvent: Sendable {
    case status(ConnectionStatus)
    case allMids([String: Double])
    case l2Book(coin: String, snapshot: OrderBookSnapshot)
}

/// Real-time Hyperliquid WebSocket client subscribing to:
/// - `allMids` (mark prices for all coins -> ticker, latest candle, position PnL/ROE)
/// - `l2Book` (live order book for the currently selected coin)
public final class HyperliquidWebSocket: @unchecked Sendable {
    private let network: HyperliquidNetwork
    private let session: URLSession
    private let lock = NSLock()
    private var activeCoin: String
    private var currentTask: URLSessionWebSocketTask?

    public init(network: HyperliquidNetwork, initialCoin: String, session: URLSession = .shared) {
        self.network = network
        self.activeCoin = initialCoin
        self.session = session
    }

    public func switchCoin(to newCoin: String) {
        lock.lock()
        let oldCoin = activeCoin
        activeCoin = newCoin
        let task = currentTask
        lock.unlock()

        guard oldCoin != newCoin, let task else { return }
        let unsub = #"{"method":"unsubscribe","subscription":{"type":"l2Book","coin":"\#(oldCoin)"}}"#
        let sub = #"{"method":"subscribe","subscription":{"type":"l2Book","coin":"\#(newCoin)"}}"#
        task.send(.string(unsub)) { _ in }
        task.send(.string(sub)) { _ in }
    }

    public func events() -> AsyncStream<HyperliquidWSEvent> {
        AsyncStream { continuation in
            let runner = Task {
                var attempt = 0
                while !Task.isCancelled {
                    let task = session.webSocketTask(with: network.wsURL)
                    self.lock.lock()
                    self.currentTask = task
                    let coin = self.activeCoin
                    self.lock.unlock()

                    task.resume()
                    var hasReceivedData = false

                    // Subscribe to allMids and active coin l2Book
                    let allMidsSub = #"{"method":"subscribe","subscription":{"type":"allMids"}}"#
                    let l2Sub = #"{"method":"subscribe","subscription":{"type":"l2Book","coin":"\#(coin)"}}"#
                    try? await task.send(.string(allMidsSub))
                    try? await task.send(.string(l2Sub))

                    // Hyperliquid expects periodic JSON {"method":"ping"} heartbeat
                    let heartbeat = Task {
                        while !Task.isCancelled {
                            try? await Task.sleep(nanoseconds: 20_000_000_000)
                            if Task.isCancelled { break }
                            do {
                                try await task.send(.string(#"{"method":"ping"}"#))
                            } catch {
                                task.cancel(with: .goingAway, reason: nil)
                                break
                            }
                        }
                    }

                    while !Task.isCancelled {
                        do {
                            let message = try await task.receive()
                            if let event = Self.parse(message: message) {
                                // `resume()` only starts the handshake; data is the proof of a connection.
                                if !hasReceivedData {
                                    hasReceivedData = true
                                    attempt = 0
                                    continuation.yield(.status(.connected))
                                }
                                continuation.yield(event)
                            }
                        } catch {
                            break
                        }
                    }

                    heartbeat.cancel()
                    task.cancel(with: .goingAway, reason: nil)
                    self.lock.lock()
                    if self.currentTask === task {
                        self.currentTask = nil
                    }
                    self.lock.unlock()

                    if Task.isCancelled { break }
                    attempt += 1
                    continuation.yield(.status(.reconnecting(attempt: attempt)))
                    let delay = min(pow(2.0, Double(attempt - 1)), 20.0)
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in
                runner.cancel()
                self.lock.lock()
                let task = self.currentTask
                self.currentTask = nil
                self.lock.unlock()
                task?.cancel(with: .goingAway, reason: nil)
            }
        }
    }

    private static func parse(message: URLSessionWebSocketTask.Message) -> HyperliquidWSEvent? {
        let data: Data?
        switch message {
        case .string(let str): data = str.data(using: .utf8)
        case .data(let raw): data = raw
        @unknown default: data = nil
        }
        guard let data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let channel = json["channel"] as? String else {
            return nil
        }

        if channel == "allMids",
           let payload = json["data"] as? [String: Any],
           let rawMids = payload["mids"] as? [String: String] {
            var parsed: [String: Double] = [:]
            parsed.reserveCapacity(rawMids.count)
            for (k, v) in rawMids {
                if let d = Double(v), d.isFinite, d > 0 {
                    parsed[k] = d
                }
            }
            return parsed.isEmpty ? nil : .allMids(parsed)
        }

        if channel == "l2Book",
           let payload = json["data"] as? [String: Any],
           let coin = payload["coin"] as? String,
           let levels = payload["levels"] as? [[[String: Any]]],
           levels.count == 2 {
            let rawBids = levels[0].prefix(20)
            let rawAsks = levels[1].prefix(20)

            func makeLevels(_ raw: ArraySlice<[String: Any]>, side: TradeSide) -> [(price: Double, notional: Double)] {
                raw.compactMap { item in
                    guard let pxStr = item["px"] as? String, let px = Double(pxStr),
                          let szStr = item["sz"] as? String, let sz = Double(szStr),
                          px > 0, sz > 0 else {
                        return nil
                    }
                    return (px, px * sz)
                }
            }

            let bidsRaw = makeLevels(rawBids, side: .long)
            let asksRaw = makeLevels(rawAsks, side: .short)
            let maxNotional = max(
                bidsRaw.map(\.notional).max() ?? 1,
                asksRaw.map(\.notional).max() ?? 1,
                1
            )

            let asks = asksRaw.reversed().map {
                OrderBookLevel(side: .short, price: $0.price, sizeUSDC: $0.notional, depthRatio: $0.notional / maxNotional)
            }
            let bids = bidsRaw.map {
                OrderBookLevel(side: .long, price: $0.price, sizeUSDC: $0.notional, depthRatio: $0.notional / maxNotional)
            }
            let bestBid = bidsRaw.first?.price ?? 0
            let bestAsk = asksRaw.first?.price ?? 0
            let mid = (bestBid > 0 && bestAsk > 0) ? (bestBid + bestAsk) / 2.0 : max(bestBid, bestAsk)
            guard mid > 0 else { return nil }

            let snap = OrderBookSnapshot(symbol: "\(coin)-USDC", midPrice: mid, asks: asks, bids: bids)
            return .l2Book(coin: coin, snapshot: snap)
        }

        return nil
    }
}
