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
    struct BookSubscription: Equatable, Sendable {
        let coin: String
        /// Server-side price aggregation; `nil` is full precision.
        let nSigFigs: Int?

        /// Unsubscribing requires the same fields the subscription was made with.
        func message(method: String) -> String {
            let aggregation = nSigFigs.map { #","nSigFigs":\#($0)"# } ?? ""
            return #"{"method":"\#(method)","subscription":{"type":"l2Book","coin":"\#(coin)"\#(aggregation)}}"#
        }
    }

    private let network: HyperliquidNetwork
    private let session: URLSession
    private let lock = NSLock()
    private var wantedBook: BookSubscription
    /// What the current socket is subscribed to; `nil` until its first subscription was sent.
    private var sentBook: BookSubscription?
    private var currentTask: URLSessionWebSocketTask?

    public init(network: HyperliquidNetwork, initialCoin: String, session: URLSession = .shared) {
        self.network = network
        self.wantedBook = BookSubscription(coin: initialCoin, nSigFigs: nil)
        self.session = session
    }

    public func setBookSubscription(coin: String, nSigFigs: Int?) {
        lock.withLock { wantedBook = BookSubscription(coin: coin, nSigFigs: nSigFigs) }
        reconcileBookSubscription()
    }

    /// Replaces the socket's book subscription when it differs from the wanted one. A second
    /// subscription must never be added: both would feed the same view.
    private func reconcileBookSubscription() {
        lock.withLock {
            guard let task = currentTask, let sent = sentBook, sent != wantedBook else { return }
            sentBook = wantedBook
            // Queued inside the lock so that concurrent callers cannot interleave the pairs.
            task.send(.string(sent.message(method: "unsubscribe"))) { _ in }
            task.send(.string(wantedBook.message(method: "subscribe"))) { _ in }
        }
    }

    public func events() -> AsyncStream<HyperliquidWSEvent> {
        AsyncStream { continuation in
            let runner = Task {
                var attempt = 0
                while !Task.isCancelled {
                    let task = session.webSocketTask(with: network.wsURL)
                    self.lock.withLock {
                        self.currentTask = task
                        self.sentBook = nil
                    }

                    task.resume()
                    var hasReceivedData = false

                    // Subscribe to allMids and active coin l2Book
                    let allMidsSub = #"{"method":"subscribe","subscription":{"type":"allMids"}}"#
                    try? await task.send(.string(allMidsSub))
                    let book = self.lock.withLock { self.wantedBook }
                    try? await task.send(.string(book.message(method: "subscribe")))
                    self.lock.withLock { self.sentBook = book }
                    // The wanted book may have changed while the first subscription was going out.
                    self.reconcileBookSubscription()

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
                    self.lock.withLock {
                        if self.currentTask === task {
                            self.currentTask = nil
                        }
                    }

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
