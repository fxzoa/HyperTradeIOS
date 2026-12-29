import Foundation
import Observation

public enum ConnectionStatus: Sendable, Equatable {
    case connected
    case reconnecting(attempt: Int)
    case mock
}

@MainActor
@Observable
public final class TradingStore {
    public var language: AppLanguage = .zhHans
    public var connectionStatus: ConnectionStatus = .mock
    public var selectedTickSize: Double = 0.01

    public var activeTicker: MarketTicker
    public var orderBook: OrderBookSnapshot
    public var candles: [Candle] = []
    public var fundingPoints: [FundingPoint] = []
    public var positions: [Position] = []
    public var openOrders: [OpenOrder] = []
    public var tradeHistory: [TradeFill] = []
    public var fundingHistory: [FundingPayment] = []
    public var balances: [AssetBalance] = []
    public var account: AccountSummary

    private let engine: TradingEngineActor
    private var streamTask: Task<Void, Never>?

    public init(engine: TradingEngineActor = TradingEngineActor()) {
        self.engine = engine
        self.activeTicker = MarketTicker(
            symbol: "INIT-USDC",
            baseAsset: "INIT",
            maxLeverage: 3,
            markPrice: 0.22843,
            change24h: 0.02198,
            change24hPercent: 10.65,
            priceDecimals: 5
        )
        self.orderBook = TradingEngineActor.makeOrderBook(symbol: "INIT-USDC", mid: 0.22854, tickSize: 0.01)
        self.account = AccountSummary(
            unifiedAccountRatioPercent: 47.74,
            portfolioValueUSDC: 11051.84,
            unrealizedPnLUSDC: -560.45,
            maintMarginUSDC: 5276.35,
            unifiedLeverage: 16.52,
            availableUSDC: 1397.33
        )
    }

    public func t(_ key: L10nKey) -> String {
        L10n.text(key, lang: language)
    }

    public func start(stream: any MarketStreamProtocol = MockMarketStream()) {
        stop()
        streamTask = Task { [weak self] in
            guard let self else { return }
            let initial = await self.engine.currentSnapshot()
            self.apply(initial)

            for await event in stream.events() {
                if Task.isCancelled { break }
                switch event {
                case .status(let status):
                    self.connectionStatus = status
                case .priceTick(let price):
                    let snap = await self.engine.applyMarketTick(markPrice: price, tickSize: self.selectedTickSize)
                    self.apply(snap)
                }
            }
        }
    }

    public func stop() {
        streamTask?.cancel()
        streamTask = nil
    }

    public func updateTickSize(_ newSize: Double) {
        selectedTickSize = newSize
        Task {
            let snap = await engine.applyMarketTick(markPrice: activeTicker.markPrice, tickSize: newSize)
            apply(snap)
        }
    }

    public func submitOrder(
        side: TradeSide,
        type: OrderType,
        price: Double,
        size: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) {
        Task {
            let snap = await engine.placeOrder(
                side: side,
                type: type,
                price: price,
                size: size,
                reduceOnly: reduceOnly,
                tif: tif
            )
            apply(snap)
        }
    }

    public func cancelOrder(id: UUID) {
        Task {
            let snap = await engine.cancelOrder(id: id)
            apply(snap)
        }
    }

    public func cancelAllOrders() {
        Task {
            let snap = await engine.cancelAllOrders()
            apply(snap)
        }
    }

    public func closePosition(id: UUID) {
        Task {
            let snap = await engine.closePosition(id: id)
            apply(snap)
        }
    }

    private func apply(_ snapshot: TradingSnapshot) {
        activeTicker = snapshot.activeTicker
        orderBook = snapshot.orderBook
        candles = snapshot.candles
        fundingPoints = snapshot.fundingPoints
        positions = snapshot.positions
        openOrders = snapshot.openOrders
        tradeHistory = snapshot.tradeHistory
        fundingHistory = snapshot.fundingHistory
        balances = snapshot.balances
        account = snapshot.account
    }
}
