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
    public var language: AppLanguage = .ja {
        didSet { persistPreferences() }
    }
    public var isDarkMode: Bool = true {
        didSet { persistPreferences() }
    }
    public var connectionStatus: ConnectionStatus = .mock
    public var selectedTickSize: Double = 0.001
    public var activeTimeframe: String = "1H" {
        didSet { persistPreferences() }
    }
    public var orderBookDisplayMode: OrderBookDisplayMode = .split
    public var chartStyle: ChartStyleType = .candles {
        didSet { persistPreferences() }
    }
    public var showMA: Bool = false {
        didSet { persistPreferences() }
    }
    public var showBB: Bool = false {
        didSet { persistPreferences() }
    }
    public var marketSortColumn: MarketSortColumn = .volume {
        didSet { persistPreferences() }
    }
    public var marketSortAscending: Bool = false {
        didSet { persistPreferences() }
    }
    public var marketSelectedCategory: String = "All" {
        didSet { persistPreferences() }
    }
    public var chartVisibleCandles: Int = ChartZoom.defaultCandles {
        didSet { persistPreferences() }
    }
    public var settings = SettingsState() {
        didSet { persistPreferences() }
    }
    public var walletProfile: WalletProfile?
    public var statusMessage: String?
    public var errorMessage: String?

    public var markets: [MarketTicker] = []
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
    public var orderDraft = OrderFormDraft()
    /// True from the moment a signed action starts until the account has been resynced.
    public internal(set) var isSubmitting = false

    public let walletStore: WalletProfileStore
    public let preferencesStore: UserPreferencesStore
    public let infoClient: HyperliquidInfoClient
    public var exchangeSigner: (any HyperliquidExchangeSigning)?

    let engine: TradingEngineActor
    var streamTask: Task<Void, Never>?
    var wsClient: HyperliquidWebSocket?
    var wsTask: Task<Void, Never>?
    var pollTask: Task<Void, Never>?
    var candleTask: Task<Void, Never>?
    var cachedHasPrivateKey: Bool = false
    var marketContextPollTick: Int = 0
    var consecutivePollErrors: Int = 0
    @ObservationIgnored var lastMarketDataAt: Date?
    @ObservationIgnored var lastAccountSyncAt: Date?
    /// Bumped around every signed action so that an older in-flight poll result is discarded.
    @ObservationIgnored var accountEpoch: Int = 0
    private var isLoadingPreferences: Bool = false
    private var savedFavoriteSymbols: [String]?
    private var savedLastSelectedSymbol: String?
    @ObservationIgnored let fillAlerts = FillAlertService()
    @ObservationIgnored var knownFillTids: Set<Int64>?
    @ObservationIgnored var isSceneActive: Bool = true

    public var isRealMode: Bool {
        walletProfile != nil && cachedHasPrivateKey
    }

    public init(
        engine: TradingEngineActor = TradingEngineActor(),
        walletStore: WalletProfileStore = WalletProfileStore(),
        preferencesStore: UserPreferencesStore = UserPreferencesStore(),
        infoClient: HyperliquidInfoClient = HyperliquidInfoClient(),
        exchangeSigner: (any HyperliquidExchangeSigning)? = HyperliquidExchangeSigner()
    ) {
        self.engine = engine
        self.walletStore = walletStore
        self.preferencesStore = preferencesStore
        self.infoClient = infoClient
        self.exchangeSigner = exchangeSigner
        let loaded = walletStore.loadProfile()
        self.walletProfile = loaded
        self.cachedHasPrivateKey = loaded.map { walletStore.hasPrivateKey(for: $0) } ?? false

        let prefs = preferencesStore.load()
        self.isLoadingPreferences = true
        self.language = prefs.language
        self.isDarkMode = prefs.isDarkMode
        self.settings = prefs.settings
        self.activeTimeframe = prefs.activeTimeframe
        self.chartStyle = prefs.chartStyle
        self.showMA = prefs.showMA
        self.showBB = prefs.showBB
        self.marketSortColumn = prefs.marketSortColumn ?? .volume
        self.marketSortAscending = prefs.marketSortAscending ?? false
        self.marketSelectedCategory = prefs.marketSelectedCategory ?? "All"
        self.chartVisibleCandles = ChartZoom.clamp(prefs.chartVisibleCandles ?? ChartZoom.defaultCandles)
        self.savedFavoriteSymbols = prefs.favoriteSymbols
        self.savedLastSelectedSymbol = prefs.lastSelectedSymbol
        self.isLoadingPreferences = false

        let placeholder = MarketTicker.placeholder
        self.activeTicker = placeholder
        self.orderBook = OrderBookSnapshot(symbol: placeholder.symbol, midPrice: 0, asks: [], bids: [])
        self.account = AccountSummary(
            unifiedAccountRatioPercent: 0,
            portfolioValueUSDC: 0,
            unrealizedPnLUSDC: 0,
            maintMarginUSDC: 0,
            unifiedLeverage: 0,
            availableUSDC: 0
        )
    }

    /// Position on the active coin: the only known source of its leverage and margin mode.
    public var activePosition: Position? {
        positions.first { $0.baseAsset == activeTicker.baseAsset }
    }

    /// Size slider ceiling. Without a position the leverage is unknown, so 1x is assumed.
    public var maxOrderUSDC: Double {
        max(0, account.availableUSDC * Double(max(activePosition?.leverage ?? 1, 1)))
    }

    public func referencePrice(for pos: Position) -> Double? {
        let marketMark = markets.first(where: { $0.baseAsset == pos.baseAsset })?.markPrice
        let refPrice: Double = {
            if let m = marketMark, m.isFinite, m > 0 { return m }
            return pos.markPrice
        }()
        guard refPrice.isFinite, refPrice > 0 else { return nil }
        return refPrice
    }

    /// The order the form currently describes, or `nil` while it is incomplete.
    public func makeOrderRequest() -> OrderRequest? {
        OrderRequest(
            coin: activeTicker.baseAsset,
            side: orderDraft.side,
            type: orderDraft.type,
            enteredPrice: TrimNumberFormatter.parseGrouped(orderDraft.priceText),
            markPrice: activeTicker.markPrice,
            notionalUSDC: TrimNumberFormatter.parseGrouped(orderDraft.sizeText),
            reduceOnly: orderDraft.reduceOnly,
            tif: orderDraft.tif,
            profile: isRealMode ? walletProfile : nil
        )
    }

    public func t(_ key: L10nKey) -> String {
        L10n.text(key, lang: language)
    }

    public func tickDecimals(for tick: Double) -> Int {
        if tick >= 1 { return 0 }
        guard tick.isFinite, tick > 0 else { return activeTicker.priceDecimals }
        return max(0, Int(ceil(-log10(tick) - 1e-9)))
    }

    public func formatTick(_ tick: Double) -> String {
        TrimNumberFormatter.format(tick, maxDecimals: max(tickDecimals(for: tick), 0))
    }

    public func clearBanner() {
        statusMessage = nil
        errorMessage = nil
    }

    public func start(stream: (any MarketStreamProtocol)? = nil) {
        stop()
        streamTask = Task { [weak self] in
            guard let self else { return }
            let initial = await self.engine.applyPreferences(
                favoriteSymbols: self.savedFavoriteSymbols,
                activeSymbol: self.savedLastSelectedSymbol,
                activeTimeframe: self.activeTimeframe
            )
            self.isLoadingPreferences = true
            self.apply(initial)
            self.isLoadingPreferences = false

            if self.isRealMode {
                await self.refreshLiveData()
                self.startLiveSync()
                return
            }

            // Load full public PERP universe even before wallet registration
            if let contexts = try? await self.infoClient.fetchMarketContexts(network: .mainnet) {
                let snap = await self.engine.applyMarketContexts(contexts)
                self.apply(snap)
            }
            await self.refreshFundingPointsFromAPI()

            guard let stream else { return }
            for await event in stream.events() {
                if Task.isCancelled || self.isRealMode { break }
                switch event {
                case .status(let status):
                    self.connectionStatus = status
                case .priceTick(let deltaPrice):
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
        stopLiveSync()
    }

    public func setSceneActive(_ active: Bool) {
        isSceneActive = active
        guard isRealMode else { return }
        if active {
            startLiveSync()
            Task { await refreshLiveData() }
        } else if !settings.bgFillNotify {
            stopLiveSync()
        }
    }

    nonisolated static func freshFills(
        from fills: [TradeFill],
        known: Set<Int64>,
        now: Date,
        window: TimeInterval
    ) -> [TradeFill] {
        let cutoff = now.addingTimeInterval(-window)
        return fills
            .filter { fill in
                guard let tid = fill.exchangeTid else { return false }
                return !known.contains(tid) && fill.timestamp >= cutoff
            }
            .sorted { $0.timestamp < $1.timestamp }
    }

    public func selectMarket(symbol: String) {
        savedLastSelectedSymbol = symbol
        persistPreferences()
        let target = markets.first(where: { $0.symbol == symbol })
        if let target {
            selectedTickSize = defaultTickSize(for: target)
        }
        let coin = target?.baseAsset ?? activeTicker.baseAsset

        candleTask?.cancel()
        candleTask = Task {
            let snap = await engine.selectMarket(symbol: symbol, tickSize: selectedTickSize)
            apply(snap)
            if isRealMode {
                await refreshCandlesFromAPI(timeframe: activeTimeframe)
            }
            await refreshFundingPointsFromAPI(coin: coin)
        }
    }

    public func selectTimeframe(_ timeframe: String) {
        activeTimeframe = timeframe
        candleTask?.cancel()
        candleTask = Task {
            let snap = await engine.selectTimeframe(timeframe)
            apply(snap)
            if isRealMode {
                await refreshCandlesFromAPI(timeframe: timeframe)
            }
        }
    }

    public func toggleFavorite(symbol: String) {
        Task {
            let snap = await engine.toggleFavorite(symbol: symbol)
            apply(snap)
            savedFavoriteSymbols = await engine.currentFavoriteSymbols()
            persistPreferences()
        }
    }

    private func persistPreferences() {
        guard !isLoadingPreferences else { return }
        preferencesStore.save(
            UserPreferences(
                favoriteSymbols: savedFavoriteSymbols,
                language: language,
                isDarkMode: isDarkMode,
                settings: settings,
                activeTimeframe: activeTimeframe,
                chartStyle: chartStyle,
                showMA: showMA,
                showBB: showBB,
                lastSelectedSymbol: savedLastSelectedSymbol,
                marketSortColumn: marketSortColumn,
                marketSortAscending: marketSortAscending,
                marketSelectedCategory: marketSelectedCategory,
                chartVisibleCandles: chartVisibleCandles
            )
        )
    }

    public func tickOptions(for ticker: MarketTicker) -> [Double] {
        let price = ticker.markPrice
        guard price.isFinite, price > 0 else {
            let base = MarketTicker.fallbackTickSize(forPriceDecimals: ticker.priceDecimals)
            return [base * 100, base * 10, base]
        }
        let maxExp = round(log10(price * 0.01))
        return [pow(10.0, maxExp), pow(10.0, maxExp - 1), pow(10.0, maxExp - 2)]
    }

    /// The second entry of the tick menu: one step coarser than the finest.
    public func defaultTickSize(for ticker: MarketTicker) -> Double {
        let options = tickOptions(for: ticker)
        return options.count > 1 ? options[1] : (options.first ?? 0.001)
    }

    /// Asks the exchange for a book aggregated to the displayed tick. Called on every snapshot
    /// because the coin, the tick and the price magnitude all change it; no-op when unchanged.
    func syncBookSubscription() {
        wsClient?.setBookSubscription(
            coin: activeTicker.baseAsset,
            nSigFigs: OrderBookAggregation.significantFigures(tick: selectedTickSize, price: activeTicker.markPrice)
        )
    }

    public func updateTickSize(_ newSize: Double) {
        selectedTickSize = newSize
        syncBookSubscription()
        Task {
            let snap = await engine.regroupOrderBook(tickSize: newSize)
            apply(snap)
        }
    }

    func apply(_ snapshot: TradingSnapshot) {
        let symbolChanged = activeTicker.symbol != snapshot.activeTicker.symbol
        // A tick picked before the price was known could stay valid by coincidence.
        let hadNoPrice = !(activeTicker.markPrice > 0)
        markets = snapshot.markets
        activeTicker = snapshot.activeTicker
        if orderDraft.pricedSymbol != activeTicker.symbol {
            orderDraft.syncPrice(symbol: activeTicker.symbol, markPrice: activeTicker.markPrice, decimals: activeTicker.priceDecimals)
        }
        activeTimeframe = snapshot.activeTimeframe
        let validOptions = tickOptions(for: snapshot.activeTicker)
        let isCurrentValid = validOptions.contains { abs($0 - selectedTickSize) <= max($0, selectedTickSize) * 1e-6 }
        if symbolChanged || hadNoPrice || !isCurrentValid {
            selectedTickSize = defaultTickSize(for: snapshot.activeTicker)
        }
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
        syncBookSubscription()
    }
}
