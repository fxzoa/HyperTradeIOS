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
    public var language: AppLanguage = .ja
    public var isDarkMode: Bool = true
    public var connectionStatus: ConnectionStatus = .mock
    public var selectedTickSize: Double = 0.001
    public var orderBookDisplayMode: OrderBookDisplayMode = .split
    public var chartStyle: ChartStyleType = .candles
    public var showMA: Bool = false
    public var showBB: Bool = false
    public var settings = SettingsState()
    public var authSession: AuthSession?

    public var markets: [MarketTicker] = TradingEngineActor.seedMarkets()
    public var activeTicker: MarketTicker
    public var orderBook: OrderBookSnapshot
    public var candles: [Candle] = []
    public var fundingPoints: [FundingPoint] = []
    public var positions: [Position] = []
    public var openOrders: [OpenOrder] = []
    public var orderHistory: [OrderHistoryItem] = []
    public var tradeHistory: [TradeFill] = []
    public var fundingHistory: [FundingPayment] = []
    public var balances: [AssetBalance] = []
    public var account: AccountSummary

    private let engine: TradingEngineActor
    private var streamTask: Task<Void, Never>?

    public init(engine: TradingEngineActor = TradingEngineActor()) {
        self.engine = engine
        let first = TradingEngineActor.seedMarkets()[0]
        self.activeTicker = first
        self.orderBook = TradingEngineActor.makeOrderBook(symbol: first.symbol, mid: first.markPrice, tickSize: 0.001)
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

    public func tickDecimals(for tick: Double) -> Int {
        if tick >= 1 { return 0 }
        let raw = String(format: "%.5f", tick)
        let trimmed = raw.replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
        if let dot = trimmed.firstIndex(of: ".") {
            return trimmed.distance(from: trimmed.index(after: dot), to: trimmed.endIndex)
        }
        return activeTicker.priceDecimals
    }

    public func formatTick(_ tick: Double) -> String {
        String(format: "%.\(tickDecimals(for: tick))f", tick)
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
                case .priceTick(let deltaPrice):
                    // Scale tick smoothly relative to the currently selected coin
                    let ratio = max(0.985, min(1.015, deltaPrice / 0.22843))
                    let scaled = self.activeTicker.markPrice * (0.998 + 0.004 * (ratio - 0.985) / 0.03)
                    let snap = await self.engine.applyMarketTick(markPrice: scaled, tickSize: self.selectedTickSize)
                    self.apply(snap)
                }
            }
        }
    }

    public func stop() {
        streamTask?.cancel()
        streamTask = nil
    }

    public func selectMarket(symbol: String) {
        let targetDecimals = markets.first(where: { $0.symbol == symbol })?.priceDecimals ?? 2
        let defaultTick = pow(10.0, -Double(min(targetDecimals, 5)))
        selectedTickSize = max(0.00001, defaultTick)
        Task {
            let snap = await engine.selectMarket(symbol: symbol, tickSize: selectedTickSize)
            apply(snap)
        }
    }

    public func toggleFavorite(symbol: String) {
        Task {
            let snap = await engine.toggleFavorite(symbol: symbol)
            apply(snap)
        }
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

    public func signInWith2FA(email: String, method: TwoFAMethod, code: String) -> Bool {
        let digits = code.filter(\.isNumber)
        guard !email.trimmingCharacters(in: .whitespaces).isEmpty, digits.count == 6 else {
            return false
        }
        // NOTE: Replace this local stub with your real backend / Email OTP / TOTP verification API.
        authSession = AuthSession(email: email.trimmingCharacters(in: .whitespaces), method: method, isLiveConnected: false)
        return true
    }

    public func signOut() {
        authSession = nil
    }

    private func apply(_ snapshot: TradingSnapshot) {
        markets = snapshot.markets
        activeTicker = snapshot.activeTicker
        orderBook = snapshot.orderBook
        candles = snapshot.candles
        fundingPoints = snapshot.fundingPoints
        positions = snapshot.positions
        openOrders = snapshot.openOrders
        orderHistory = snapshot.orderHistory
        tradeHistory = snapshot.tradeHistory
        fundingHistory = snapshot.fundingHistory
        balances = snapshot.balances
        account = snapshot.account
    }
}
