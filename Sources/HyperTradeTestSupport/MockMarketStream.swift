import Foundation
import HyperTradeCore

/// Deterministic offline tick generator so the UI, ring buffer, and Actor state
/// can be exercised in tests without live exchange credentials.
public struct MockMarketStream: MarketStreamProtocol, Sendable {
    private let initialPrice: Double
    private let intervalMs: UInt64

    public init(initialPrice: Double = 0.22843, intervalMs: UInt64 = 650) {
        self.initialPrice = initialPrice
        self.intervalMs = intervalMs
    }

    public func events() -> AsyncStream<MarketStreamEvent> {
        AsyncStream { continuation in
            let task = Task {
                continuation.yield(.status(.mock))
                var price = initialPrice
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: intervalMs * 1_000_000)
                    if Task.isCancelled { break }
                    let step = Double.random(in: -0.0018...0.0019)
                    price = max(0.05, price + step)
                    continuation.yield(.priceTick(price))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
