import Foundation

extension TradingStore {
    // MARK: - Live Sync & Wallet (Keychain)

    func startLiveSync() {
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
                    let snap = await self.engine.applyLiveOrderBook(book, tickSize: self.selectedTickSize)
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
        marketContextPollTick += 1
        let shouldRefreshContexts = (marketContextPollTick % 3 == 0)
        let shouldRefreshFills = (marketContextPollTick % 12 == 0)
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
            let liveAccount = try await accountTask
            var snap = await engine.applyLiveAccount(liveAccount)
            if let contexts {
                snap = await engine.applyMarketContexts(contexts)
            }
            if let liveFills {
                snap = await engine.applyLiveTradeHistory(liveFills)
            }
            apply(snap)
            consecutivePollErrors = 0
        } catch {
            consecutivePollErrors += 1
            if consecutivePollErrors >= 3 {
                errorMessage = "Account sync failed (\(consecutivePollErrors)x): \(error.localizedDescription)"
            }
        }
    }

    public func refreshLiveData() async {
        guard let profile = walletProfile else { return }
        do {
            async let midsTask = infoClient.fetchAllMids(network: profile.network)
            async let contextsTask = infoClient.fetchMarketContexts(network: profile.network)
            async let candlesTask = infoClient.fetchCandles(
                coin: activeTicker.baseAsset,
                interval: HyperliquidInfoClient.apiInterval(for: activeTimeframe),
                network: profile.network
            )
            let mids = try await midsTask
            let contexts = try? await contextsTask
            let liveCandles = try await candlesTask
            let liveAccount = try await infoClient.fetchLiveAccount(
                userAddress: profile.walletAddress,
                network: profile.network,
                mids: mids
            )
            let liveFills = try? await infoClient.fetchUserFills(
                userAddress: profile.walletAddress,
                network: profile.network
            )

            var snap = await engine.applyLiveMids(mids, tickSize: selectedTickSize)
            if let contexts {
                snap = await engine.applyMarketContexts(contexts)
            }
            snap = await engine.replaceCandles(liveCandles, timeframe: activeTimeframe)
            snap = await engine.applyLiveAccount(liveAccount)
            if let liveFills {
                snap = await engine.applyLiveTradeHistory(liveFills)
            }
            apply(snap)
            connectionStatus = .connected
            errorMessage = nil
        } catch {
            connectionStatus = .reconnecting(attempt: 1)
            errorMessage = error.localizedDescription
        }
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
