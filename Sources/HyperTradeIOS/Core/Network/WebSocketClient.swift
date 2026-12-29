import Foundation

/// Resilient URLSessionWebSocketTask client with exponential backoff reconnection
/// and periodic heartbeat ping monitoring.
public final class WebSocketClient: MarketStreamProtocol, @unchecked Sendable {
    private let endpoint: URL
    private let subscribePayload: String
    private let session: URLSession
    private let heartbeatIntervalSec: TimeInterval
    private let maxBackoffSec: TimeInterval

    public init(
        endpoint: URL,
        subscribePayload: String = #"{"method":"subscribe","subscription":{"type":"allMids"}}"#,
        session: URLSession = .shared,
        heartbeatIntervalSec: TimeInterval = 15,
        maxBackoffSec: TimeInterval = 30
    ) {
        self.endpoint = endpoint
        self.subscribePayload = subscribePayload
        self.session = session
        self.heartbeatIntervalSec = heartbeatIntervalSec
        self.maxBackoffSec = maxBackoffSec
    }

    public func events() -> AsyncStream<MarketStreamEvent> {
        AsyncStream { continuation in
            let runner = Task {
                var attempt = 0
                while !Task.isCancelled {
                    let task = session.webSocketTask(with: endpoint)
                    task.resume()
                    continuation.yield(.status(.connected))
                    attempt = 0

                    // Optional initial subscription frame
                    try? await task.send(.string(subscribePayload))

                    let heartbeat = Task {
                        while !Task.isCancelled {
                            try? await Task.sleep(nanoseconds: UInt64(heartbeatIntervalSec * 1_000_000_000))
                            if Task.isCancelled { break }
                            let pingFailed = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
                                task.sendPing { error in
                                    cont.resume(returning: error != nil)
                                }
                            }
                            if pingFailed {
                                task.cancel(with: .goingAway, reason: nil)
                                break
                            }
                        }
                    }

                    // Receive loop
                    while !Task.isCancelled {
                        do {
                            let message = try await task.receive()
                            if let price = Self.parseMarkPrice(from: message) {
                                continuation.yield(.priceTick(price))
                            }
                        } catch {
                            break
                        }
                    }

                    heartbeat.cancel()
                    task.cancel(with: .goingAway, reason: nil)

                    if Task.isCancelled { break }
                    attempt += 1
                    continuation.yield(.status(.reconnecting(attempt: attempt)))
                    let delay = min(pow(2.0, Double(attempt - 1)), maxBackoffSec)
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in
                runner.cancel()
            }
        }
    }

    /// Minimal parser supporting `{"price": 0.2285}` or Hyperliquid-like `{"data":{"mids":{"INIT":"0.2285"}}}`.
    private static func parseMarkPrice(from message: URLSessionWebSocketTask.Message) -> Double? {
        let data: Data?
        switch message {
        case .string(let str): data = str.data(using: .utf8)
        case .data(let raw): data = raw
        @unknown default: data = nil
        }
        guard let data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let price = json["price"] as? Double {
            return price
        }
        if let nested = json["data"] as? [String: Any],
           let mids = nested["mids"] as? [String: String],
           let initStr = mids["INIT"],
           let parsed = Double(initStr) {
            return parsed
        }
        return nil
    }
}
