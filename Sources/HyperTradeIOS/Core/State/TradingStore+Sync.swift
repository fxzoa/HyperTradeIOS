import Foundation

private enum LiveSyncConfig {
    static let pollIntervalNanoseconds: UInt64 = 5_000_000_000
    static let marketContextPollIntervalTicks: Int = 3
    static let userFillsPollIntervalTicks: Int = 12
    static let userFundingPollIntervalTicks: Int = 12
    static let pollErrorAlertThreshold: Int = 3
    static let freshFillWindowSeconds: TimeInterval = 300
    static let marketDataMaxAge: TimeInterval = 20
    static let accountMaxAge: TimeInterval = 30
}

extension TradingStore {
    // MARK: - Live Sync & Wallet (Keychain)

    var isMarketDataFresh: Bool {
        Self.isFresh(lastMarketDataAt, maxAge: LiveSyncConfig.marketDataMaxAge)
    }

    var isAccountFresh: Bool {
        Self.isFresh(lastAccountSyncAt, maxAge: LiveSyncConfig.accountMaxAge)
    }

    nonisolated static func isFresh(_ last: Date?, maxAge: TimeInterval, now: Date = Date()) -> Bool {
        guard let last else { return false }
        return now.timeIntervalSince(last) <= maxAge
    }

    private func markStaleIfNeeded() {
        if connectionStatus == .connected && !isMarketDataFresh {
            connectionStatus = .reconnecting(attempt: 0)
        }
    }

    func startLiveSync() {
        stopLiveSync()
        guard let profile = walletProfile, cachedHasPrivateKey else { return }

        let client = HyperliquidWebSocket(network: profile.network, initialCoin: activeTicker.baseAsset)
        wsClient = client
        // Before connecting, so that the first book subscription is already aggregated.
        syncBookSubscription()
        lastMarketDataAt = nil
        connectionStatus = .reconnecting(attempt: 0)

        // Real-time WebSocket stream: allMids + active coin l2Book
        wsTask = Task { [weak self] in
            guard let self else { return }
            for await event in client.events() {
                if Task.isCancelled { break }
                switch event {
                case .status(let status):
                    // "Connected" is claimed only once prices arrive (below).
                    if status != .connected { self.connectionStatus = status }
                case .allMids(let mids):
                    self.lastMarketDataAt = Date()
                    if self.connectionStatus != .connected { self.connectionStatus = .connected }
                    let snap = await self.engine.applyLiveMids(mids, tickSize: self.selectedTickSize, updateOrderBook: false)
                    self.apply(snap)
                case .l2Book(_, let book):
                    let snap = await self.engine.applyLiveOrderBook(book, tickSize: self.selectedTickSize)
                    self.apply(snap)
                }
            }
        }

        // Periodic REST sync (every 5s) for live positions, open orders, balances & margin
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: LiveSyncConfig.pollIntervalNanoseconds)
                if Task.isCancelled { break }
                self?.markStaleIfNeeded()
                await self?.refreshAccountOnly()
            }
        }
    }

    func stopLiveSync() {
        wsTask?.cancel()
        wsTask = nil
        pollTask?.cancel()
        pollTask = nil
        candleTask?.cancel()
        candleTask = nil
        wsClient = nil
    }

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
        knownFillTids = nil
        resetAccountState()
        connectionStatus = .reconnecting(attempt: 1)
        statusMessage = "Wallet saved to Keychain (\(saved.shortAddress))"
        streamTask?.cancel()
        Task {
            apply(await engine.resetAccountData())
            await refreshLiveData()
            // The price filled in above may be from the previous network.
            orderDraft = OrderFormDraft()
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
            knownFillTids = nil
            resetAccountState()
            Task { apply(await engine.resetAccountData()) }
            connectionStatus = .mock
            statusMessage = "Wallet removed from Keychain"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Positions, orders and form input of one account or network must not be acted on in another.
    private func resetAccountState() {
        accountEpoch += 1
        lastMarketDataAt = nil
        lastAccountSyncAt = nil
        orderDraft = OrderFormDraft()
        positions = []
        openOrders = []
        orderHistory = []
        tradeHistory = []
        fundingHistory = []
        balances = []
        account = AccountSummary(
            unifiedAccountRatioPercent: 0,
            portfolioValueUSDC: 0,
            unrealizedPnLUSDC: 0,
            maintMarginUSDC: 0,
            unifiedLeverage: 0,
            availableUSDC: 0
        )
    }

    /// Returns `false` when positions and open orders could not be reloaded.
    func syncAccountAfterAction(profile: WalletProfile) async -> Bool {
        do {
            async let accountTask = infoClient.fetchLiveAccount(
                userAddress: profile.walletAddress,
                network: profile.network,
                mids: Dictionary(uniqueKeysWithValues: markets.map { ($0.baseAsset, $0.markPrice) })
            )
            let liveFills = try? await infoClient.fetchUserFills(userAddress: profile.walletAddress, network: profile.network)
            let liveAccount = try await accountTask
            guard walletProfile == profile else { return true }
            let snap = await applyAccountSnapshots(liveAccount: liveAccount, contexts: nil, liveFills: liveFills)
            apply(snap)
            lastAccountSyncAt = Date()
            return true
        } catch {
            return false
        }
    }

    private func handleLiveFills(_ fills: [TradeFill]) {
        if settings.bgFillNotify {
            fillAlerts.requestAuthorizationIfNeeded()
        }
        let currentTids = Set(fills.compactMap(\.exchangeTid))
        let previous = knownFillTids
        knownFillTids = (previous ?? []).union(currentTids)
        guard let previous else { return }

        let fresh = Self.freshFills(
            from: fills,
            known: previous,
            now: Date(),
            window: LiveSyncConfig.freshFillWindowSeconds
        )
        guard !fresh.isEmpty else { return }

        if isSceneActive {
            if settings.playSoundOnFill { fillAlerts.playFillSound() }
        } else if settings.bgFillNotify {
            for fill in fresh.suffix(5) {
                fillAlerts.postFillNotification(for: fill, withSound: settings.playSoundOnFill)
            }
        } else if settings.playSoundOnFill {
            fillAlerts.playFillSound()
        }
    }

    private func applyAccountSnapshots(
        liveAccount: LiveAccountSnapshot,
        contexts: [String: MarketContextSnapshot]?,
        liveFills: [TradeFill]?,
        liveFunding: [FundingPayment]? = nil
    ) async -> TradingSnapshot {
        var snap = await engine.applyLiveAccount(liveAccount)
        if let contexts {
            snap = await engine.applyMarketContexts(contexts)
        }
        if let liveFills {
            snap = await engine.applyLiveTradeHistory(liveFills)
            handleLiveFills(liveFills)
        }
        if let liveFunding {
            snap = await engine.applyLiveFundingHistory(liveFunding)
        }
        return snap
    }

    private func refreshAccountOnly() async {
        guard let profile = walletProfile, cachedHasPrivateKey else { return }
        marketContextPollTick += 1
        let shouldRefreshContexts = (marketContextPollTick % LiveSyncConfig.marketContextPollIntervalTicks == 0)
        let shouldRefreshFills = (marketContextPollTick % LiveSyncConfig.userFillsPollIntervalTicks == 0)
        let shouldRefreshFunding = (marketContextPollTick % LiveSyncConfig.userFundingPollIntervalTicks == 0)
        let epoch = accountEpoch
        do {
            async let accountTask = infoClient.fetchLiveAccount(
                userAddress: profile.walletAddress,
                network: profile.network,
                mids: Dictionary(uniqueKeysWithValues: markets.map { ($0.baseAsset, $0.markPrice) })
            )
            let contexts: [String: MarketContextSnapshot]? = shouldRefreshContexts
                ? (try? await infoClient.fetchMarketContexts(network: profile.network))
                : nil
            let liveFills: [TradeFill]? = shouldRefreshFills
                ? (try? await infoClient.fetchUserFills(userAddress: profile.walletAddress, network: profile.network))
                : nil
            let liveFunding: [FundingPayment]? = shouldRefreshFunding
                ? (try? await infoClient.fetchUserFunding(userAddress: profile.walletAddress, network: profile.network))
                : nil
            let liveAccount = try await accountTask
            // A result requested around an order must not count as the resync after it.
            guard epoch == accountEpoch, !isSubmitting else { return }
            let snap = await applyAccountSnapshots(
                liveAccount: liveAccount,
                contexts: contexts,
                liveFills: liveFills,
                liveFunding: liveFunding
            )
            apply(snap)
            lastAccountSyncAt = Date()
            consecutivePollErrors = 0
        } catch {
            consecutivePollErrors += 1
            if consecutivePollErrors >= LiveSyncConfig.pollErrorAlertThreshold {
                errorMessage = "Account sync failed (\(consecutivePollErrors)x): \(error.localizedDescription)"
            }
        }
    }

    public func refreshLiveData() async {
        guard let profile = walletProfile else { return }
        let epoch = accountEpoch
        do {
            async let midsTask = infoClient.fetchAllMids(network: profile.network)
            async let contextsTask = infoClient.fetchMarketContexts(network: profile.network)
            async let candlesTask = infoClient.fetchCandles(
                coin: activeTicker.baseAsset,
                interval: HyperliquidInfoClient.apiInterval(for: activeTimeframe),
                network: profile.network
            )
            let fundingCoin = activeTicker.baseAsset
            async let fundingPointsTask = infoClient.fetchFundingHistory(
                coin: fundingCoin,
                network: profile.network
            )
            let mids = try await midsTask
            let contexts = try? await contextsTask
            let liveCandles = try await candlesTask
            let liveFundingPoints = try? await fundingPointsTask
            let liveAccount = try await infoClient.fetchLiveAccount(
                userAddress: profile.walletAddress,
                network: profile.network,
                mids: mids
            )
            let liveFills = try? await infoClient.fetchUserFills(
                userAddress: profile.walletAddress,
                network: profile.network
            )
            let liveFunding = try? await infoClient.fetchUserFunding(
                userAddress: profile.walletAddress,
                network: profile.network
            )

            // Data requested before a wallet change or an order must not overwrite newer state.
            guard epoch == accountEpoch, walletProfile == profile, !isSubmitting else { return }
            _ = await engine.applyLiveMids(mids, tickSize: selectedTickSize, updateOrderBook: false)
            _ = await engine.replaceCandles(liveCandles, timeframe: activeTimeframe)
            if let liveFundingPoints, fundingCoin == activeTicker.baseAsset {
                _ = await engine.applyFundingPoints(liveFundingPoints)
            }
            let snap = await applyAccountSnapshots(
                liveAccount: liveAccount,
                contexts: contexts,
                liveFills: liveFills,
                liveFunding: liveFunding
            )
            apply(snap)
            lastAccountSyncAt = Date()
            errorMessage = nil
        } catch {
            connectionStatus = .reconnecting(attempt: 1)
            errorMessage = error.localizedDescription
        }
    }

    func refreshFundingPointsFromAPI(coin: String? = nil) async {
        let network = walletProfile?.network ?? .mainnet
        let targetCoin = coin ?? activeTicker.baseAsset
        guard let points = try? await infoClient.fetchFundingHistory(coin: targetCoin, network: network),
              targetCoin == activeTicker.baseAsset else {
            return
        }
        let snap = await engine.applyFundingPoints(points)
        apply(snap)
    }

    func refreshCandlesFromAPI(timeframe: String) async {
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
}
