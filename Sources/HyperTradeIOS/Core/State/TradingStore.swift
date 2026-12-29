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
    public var activeTimeframe: String = "1H"
    public var orderBookDisplayMode: OrderBookDisplayMode = .split
    public var chartStyle: ChartStyleType = .candles
    public var showMA: Bool = false
    public var showBB: Bool = false
    public var settings = SettingsState()
    public var authSession: AuthSession?
    public var walletProfile: WalletProfile?
    public var statusMessage: String?
    public var errorMessage: String?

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

    public let walletStore: WalletProfileStore
    public let authService: any AuthServiceProtocol
    public let infoClient: HyperliquidInfoClient
    public var exchangeSigner: (any HyperliquidExchangeSigning)?

    private let engine: TradingEngineActor
    private var streamTask: Task<Void, Never>?
    private var wsClient: HyperliquidWebSocket?
    private var wsTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var candleTask: Task<Void, Never>?
    private var cachedHasPrivateKey: Bool = false

    public var isRealMode: Bool {
        walletProfile != nil && cachedHasPrivateKey
    }

    public init(
        engine: TradingEngineActor = TradingEngineActor(),
        walletStore: WalletProfileStore = WalletProfileStore(),
        authService: any AuthServiceProtocol = LocalTwoStepAuthService(),
        infoClient: HyperliquidInfoClient = HyperliquidInfoClient(),
        exchangeSigner: (any HyperliquidExchangeSigning)? = HyperliquidExchangeSigner()
    ) {
        self.engine = engine
        self.walletStore = walletStore
        self.authService = authService
        self.infoClient = infoClient
        self.exchangeSigner = exchangeSigner
        let loaded = walletStore.loadProfile()
        self.walletProfile = loaded
        self.cachedHasPrivateKey = loaded.map { walletStore.hasPrivateKey(for: $0) } ?? false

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
        TrimNumberFormatter.format(tick, maxDecimals: max(tickDecimals(for: tick), 0))
    }

    public func clearBanner() {
        statusMessage = nil
        errorMessage = nil
    }

    public func start(stream: any MarketStreamProtocol = MockMarketStream()) {
        stop()
        streamTask = Task { [weak self] in
            guard let self else { return }
            let initial = await self.engine.currentSnapshot()
            self.apply(initial)

            if self.isRealMode {
                await self.refreshLiveData()
                self.startLiveSync()
                return
            }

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
        guard isRealMode else { return }
        if active {
            startLiveSync()
            Task { await refreshLiveData() }
        } else {
            stopLiveSync()
        }
    }

    private func startLiveSync() {
        stopLiveSync()
        guard let profile = walletProfile, cachedHasPrivateKey else { return }

        let client = HyperliquidWebSocket(network: profile.network, initialCoin: activeTicker.baseAsset)
        wsClient = client

        // Real-time WebSocket stream: allMids + active coin l2Book
        wsTask = Task { [weak self] in
            guard let self else { return }
            for await event in client.events() {
                if Task.isCancelled { break }
                switch event {
                case .status(let status):
                    self.connectionStatus = status
                case .allMids(let mids):
                    let snap = await self.engine.applyLiveMids(mids, tickSize: self.selectedTickSize, updateOrderBook: false)
                    self.apply(snap)
                case .l2Book(_, let book):
                    let snap = await self.engine.applyLiveOrderBook(book)
                    self.apply(snap)
                }
            }
        }

        // Periodic REST sync (every 5s) for live positions, open orders, balances & margin
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { break }
                await self?.refreshAccountOnly()
            }
        }
    }

    private func stopLiveSync() {
        wsTask?.cancel()
        wsTask = nil
        pollTask?.cancel()
        pollTask = nil
        candleTask?.cancel()
        candleTask = nil
        wsClient = nil
    }

    public func selectMarket(symbol: String) {
        let targetDecimals = markets.first(where: { $0.symbol == symbol })?.priceDecimals ?? 2
        let defaultTick = pow(10.0, -Double(min(targetDecimals, 5)))
        selectedTickSize = max(0.00001, defaultTick)
        let coin = markets.first(where: { $0.symbol == symbol })?.baseAsset ?? activeTicker.baseAsset
        wsClient?.switchCoin(to: coin)

        candleTask?.cancel()
        candleTask = Task {
            let snap = await engine.selectMarket(symbol: symbol, tickSize: selectedTickSize)
            apply(snap)
            if isRealMode {
                await refreshCandlesFromAPI(timeframe: activeTimeframe)
            }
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
        }
    }

    public func updateTickSize(_ newSize: Double) {
        selectedTickSize = newSize
        Task {
            let snap = await engine.applyMarketTick(markPrice: activeTicker.markPrice, tickSize: newSize)
            apply(snap)
        }
    }

    // MARK: - Live Sync & Wallet (Keychain)

    public func registerWallet(
        name: String,
        address: String,
        privateKey: String,
        network: HyperliquidNetwork
    ) throws {
        clearBanner()
        let saved = try walletStore.save(
            profile: WalletProfile(name: name, walletAddress: address, network: network),
            privateKey: privateKey
        )
        walletProfile = saved
        cachedHasPrivateKey = true
        connectionStatus = .reconnecting(attempt: 1)
        statusMessage = "Wallet saved to Keychain (\(saved.shortAddress))"
        streamTask?.cancel()
        Task {
            await refreshLiveData()
            startLiveSync()
        }
    }

    public func unregisterWallet() {
        clearBanner()
        do {
            stopLiveSync()
            try walletStore.deleteProfile()
            walletProfile = nil
            cachedHasPrivateKey = false
            connectionStatus = .mock
            statusMessage = "Wallet removed from Keychain"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshAccountOnly() async {
        guard let profile = walletProfile, cachedHasPrivateKey else { return }
        do {
            let liveAccount = try await infoClient.fetchLiveAccount(
                userAddress: profile.walletAddress,
                network: profile.network,
                mids: Dictionary(uniqueKeysWithValues: markets.map { ($0.baseAsset, $0.markPrice) })
            )
            let snap = await engine.applyLiveAccount(liveAccount)
            apply(snap)
        } catch {
            // Keep existing UI state during transient poll errors
        }
    }

    public func refreshLiveData() async {
        guard let profile = walletProfile else { return }
        do {
            async let midsTask = infoClient.fetchAllMids(network: profile.network)
            async let candlesTask = infoClient.fetchCandles(
                coin: activeTicker.baseAsset,
                interval: HyperliquidInfoClient.apiInterval(for: activeTimeframe),
                network: profile.network
            )
            let mids = try await midsTask
            let liveCandles = try await candlesTask
            let liveAccount = try await infoClient.fetchLiveAccount(
                userAddress: profile.walletAddress,
                network: profile.network,
                mids: mids
            )

            var snap = await engine.applyLiveMids(mids, tickSize: selectedTickSize)
            snap = await engine.replaceCandles(liveCandles, timeframe: activeTimeframe)
            snap = await engine.applyLiveAccount(liveAccount)
            apply(snap)
            connectionStatus = .connected
            errorMessage = nil
        } catch {
            connectionStatus = .reconnecting(attempt: 1)
            errorMessage = error.localizedDescription
        }
    }

    private func refreshCandlesFromAPI(timeframe: String) async {
        guard let profile = walletProfile else { return }
        do {
            let liveCandles = try await infoClient.fetchCandles(
                coin: activeTicker.baseAsset,
                interval: HyperliquidInfoClient.apiInterval(for: timeframe),
                network: profile.network
            )
            let snap = await engine.replaceCandles(liveCandles, timeframe: timeframe)
            apply(snap)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Orders & Positions

    public func submitOrder(
        side: TradeSide,
        type: OrderType,
        price: Double,
        size: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) {
        clearBanner()
        if let profile = walletProfile, isRealMode {
            guard let signer = exchangeSigner else {
                errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
                return
            }
            Task {
                do {
                    guard let pk = try walletStore.loadPrivateKey(for: profile) else {
                        throw WalletValidationError.invalidPrivateKey
                    }
                    try await signer.placeOrder(
                        profile: profile,
                        privateKey: pk,
                        coin: activeTicker.baseAsset,
                        isBuy: side.isLong,
                        limitPx: price,
                        sz: size,
                        reduceOnly: reduceOnly,
                        tif: tif
                    )
                    statusMessage = "Order submitted to \(profile.network.label)"
                    await refreshLiveData()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            return
        }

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
            statusMessage = "Order placed"
        }
    }

    public func cancelOrder(id: UUID) {
        clearBanner()
        if let profile = walletProfile, isRealMode {
            guard let signer = exchangeSigner else {
                errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
                return
            }
            guard let target = openOrders.first(where: { $0.id == id }), let oid = target.exchangeOid else {
                errorMessage = "Missing exchange order id (oid)."
                return
            }
            Task {
                do {
                    guard let pk = try walletStore.loadPrivateKey(for: profile) else {
                        throw WalletValidationError.invalidPrivateKey
                    }
                    try await signer.cancelOrder(profile: profile, privateKey: pk, coin: target.baseAsset, oid: oid)
                    statusMessage = "Order canceled"
                    await refreshLiveData()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            return
        }

        Task {
            let snap = await engine.cancelOrder(id: id)
            apply(snap)
            statusMessage = "Order canceled"
        }
    }

    public func cancelAllOrders() {
        clearBanner()
        if isRealMode && exchangeSigner == nil {
            errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
            return
        }
        Task {
            let snap = await engine.cancelAllOrders()
            apply(snap)
            statusMessage = "All orders canceled"
        }
    }

    public func closePosition(id: UUID) {
        clearBanner()
        if isRealMode && exchangeSigner == nil {
            errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
            return
        }
        Task {
            let snap = await engine.closePosition(id: id)
            apply(snap)
            statusMessage = "Position closed"
        }
    }

    public func limitClosePosition(id: UUID, price: Double, size: Double) {
        clearBanner()
        if let profile = walletProfile, isRealMode {
            guard let signer = exchangeSigner else {
                errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
                return
            }
            guard let pos = positions.first(where: { $0.id == id }) else { return }
            Task {
                do {
                    guard let pk = try walletStore.loadPrivateKey(for: profile) else {
                        throw WalletValidationError.invalidPrivateKey
                    }
                    try await signer.placeOrder(
                        profile: profile,
                        privateKey: pk,
                        coin: pos.baseAsset,
                        isBuy: !pos.side.isLong,
                        limitPx: price,
                        sz: min(size, abs(pos.size)),
                        reduceOnly: true,
                        tif: .gtc
                    )
                    statusMessage = "Limit close submitted"
                    await refreshLiveData()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            return
        }

        Task {
            let snap = await engine.limitClosePosition(id: id, price: price, size: size)
            apply(snap)
            statusMessage = "Limit close order placed"
        }
    }

    public func setTrailingStop(id: UUID, callbackPercent: Double) {
        clearBanner()
        if isRealMode && exchangeSigner == nil {
            errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
            return
        }
        Task {
            let snap = await engine.setTrailingStop(id: id, callbackPercent: callbackPercent)
            apply(snap)
            statusMessage = "Trailing stop order placed (\(TrimNumberFormatter.formatPercent(callbackPercent)))"
        }
    }

    public func reversePosition(id: UUID) {
        clearBanner()
        if isRealMode && exchangeSigner == nil {
            errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
            return
        }
        Task {
            let snap = await engine.reversePosition(id: id)
            apply(snap)
            statusMessage = "Position reversed"
        }
    }

    public func modifyOrder(id: UUID, newPrice: Double, newSize: Double) {
        clearBanner()
        if let profile = walletProfile, isRealMode {
            guard let signer = exchangeSigner else {
                errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
                return
            }
            guard let target = openOrders.first(where: { $0.id == id }), let oid = target.exchangeOid else {
                errorMessage = "Missing exchange order id (oid)."
                return
            }
            Task {
                do {
                    guard let pk = try walletStore.loadPrivateKey(for: profile) else {
                        throw WalletValidationError.invalidPrivateKey
                    }
                    try await signer.modifyOrder(
                        profile: profile,
                        privateKey: pk,
                        oid: oid,
                        coin: target.baseAsset,
                        isBuy: target.side.isLong,
                        limitPx: newPrice,
                        sz: newSize,
                        reduceOnly: target.reduceOnly,
                        tif: target.tif
                    )
                    statusMessage = "Order modified"
                    await refreshLiveData()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            return
        }

        Task {
            let snap = await engine.modifyOrder(id: id, newPrice: newPrice, newSize: newSize)
            apply(snap)
            statusMessage = "Order modified"
        }
    }

    // MARK: - Two-step Email + Google Auth 2FA Login

    public func sendEmailLoginCode(to email: String) async throws {
        try await authService.sendEmailCode(to: email)
    }

    public func verifyEmailLoginCode(email: String, code: String) async throws -> String {
        try await authService.verifyEmailCode(email: email, code: code)
    }

    public func completeTwoFactorLogin(email: String, emailToken: String, totpCode: String) async throws {
        let ok = try await authService.verifyTotpCode(email: email, emailToken: emailToken, code: totpCode)
        guard ok else {
            throw AuthFlowError.invalidCode
        }
        authSession = AuthSession(
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            method: .googleAuthenticator,
            isLiveConnected: isRealMode,
            walletAddress: walletProfile?.walletAddress
        )
    }

    public func signOut() {
        authSession = nil
    }

    private func apply(_ snapshot: TradingSnapshot) {
        markets = snapshot.markets
        activeTicker = snapshot.activeTicker
        activeTimeframe = snapshot.activeTimeframe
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
