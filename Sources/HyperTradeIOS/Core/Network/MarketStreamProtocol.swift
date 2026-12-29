import Foundation

public enum MarketStreamEvent: Sendable {
    case status(ConnectionStatus)
    case priceTick(Double)
}

public protocol MarketStreamProtocol: Sendable {
    func events() -> AsyncStream<MarketStreamEvent>
}
