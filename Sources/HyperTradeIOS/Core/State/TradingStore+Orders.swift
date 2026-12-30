import Foundation

extension TradingStore {
    // MARK: - Orders & Positions

    private func performSignedAction(
        successMessage: String,
        _ action: @escaping (any HyperliquidExchangeSigning, WalletProfile, String) async throws -> Void
    ) {
        guard let profile = walletProfile else { return }
        guard let signer = exchangeSigner else {
            errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
            return
        }
        Task {
            do {
                guard let pk = try walletStore.loadPrivateKey(for: profile) else {
                    throw WalletValidationError.invalidPrivateKey
                }
                try await action(signer, profile, pk)
                statusMessage = successMessage
                await refreshLiveData()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func marketRefPrice(for pos: Position) -> Double? {
        let marketMark = markets.first(where: { $0.baseAsset == pos.baseAsset })?.markPrice
        let refPrice: Double = {
            if let m = marketMark, m.isFinite, m > 0 { return m }
            return pos.markPrice
        }()
        guard refPrice.isFinite, refPrice > 0 else { return nil }
        return refPrice
    }

    private static func slippageLimitPrice(refPrice: Double, isBuy: Bool, slippageBps: Int) -> Double {
        let slippage = min(0.05, Double(max(10, slippageBps)) / 10_000.0)
        return isBuy ? refPrice * (1.0 + slippage) : refPrice * (1.0 - slippage)
    }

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
            performSignedAction(successMessage: "Order submitted to \(profile.network.label)") { [weak self] signer, profile, pk in
                guard let self else { return }
                try await signer.placeOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: self.activeTicker.baseAsset,
                    isBuy: side.isLong,
                    limitPx: price,
                    sz: size,
                    reduceOnly: reduceOnly,
                    tif: tif
                )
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
        if isRealMode {
            guard let target = openOrders.first(where: { $0.id == id }), let oid = target.exchangeOid else {
                errorMessage = "Missing exchange order id (oid)."
                return
            }
            performSignedAction(successMessage: "Order canceled") { signer, profile, pk in
                try await signer.cancelOrder(profile: profile, privateKey: pk, coin: target.baseAsset, oid: oid)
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
        if isRealMode {
            let targets = openOrders.compactMap { order -> (coin: String, oid: Int64)? in
                guard let oid = order.exchangeOid else { return nil }
                return (order.baseAsset, oid)
            }
            guard !targets.isEmpty else {
                statusMessage = "No open orders to cancel."
                return
            }
            performSignedAction(successMessage: "Canceled \(targets.count) order(s)") { signer, profile, pk in
                for target in targets {
                    try await signer.cancelOrder(profile: profile, privateKey: pk, coin: target.coin, oid: target.oid)
                }
            }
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
        if isRealMode {
            guard let pos = positions.first(where: { $0.id == id }) else { return }
            guard let refPrice = marketRefPrice(for: pos) else {
                errorMessage = "Missing mark price for \(pos.baseAsset)."
                return
            }
            let closeSize = abs(pos.size)
            guard closeSize.isFinite, closeSize > 0 else { return }
            let isBuy = !pos.side.isLong
            performSignedAction(successMessage: "Market close submitted") { signer, profile, pk in
                let limitPx = Self.slippageLimitPrice(refPrice: refPrice, isBuy: isBuy, slippageBps: profile.slippageBps)
                try await signer.placeOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: pos.baseAsset,
                    isBuy: isBuy,
                    limitPx: limitPx,
                    sz: closeSize,
                    reduceOnly: true,
                    tif: .ioc
                )
            }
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
        if isRealMode {
            guard let pos = positions.first(where: { $0.id == id }) else { return }
            performSignedAction(successMessage: "Limit close submitted") { signer, profile, pk in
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
        if isRealMode {
            guard callbackPercent.isFinite, callbackPercent > 0, callbackPercent < 50 else {
                errorMessage = "Invalid stop callback percent."
                return
            }
            guard let pos = positions.first(where: { $0.id == id }) else { return }
            guard let refPrice = marketRefPrice(for: pos) else {
                errorMessage = "Missing mark price for \(pos.baseAsset)."
                return
            }
            let closeSize = abs(pos.size)
            guard closeSize.isFinite, closeSize > 0 else { return }
            let isBuy = !pos.side.isLong
            let triggerPx = pos.side.isLong
                ? refPrice * (1.0 - callbackPercent / 100.0)
                : refPrice * (1.0 + callbackPercent / 100.0)
            performSignedAction(successMessage: "Stop trigger submitted (\(TrimNumberFormatter.formatPercent(callbackPercent)))") { signer, profile, pk in
                try await signer.placeTriggerStopOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: pos.baseAsset,
                    isBuy: isBuy,
                    triggerPx: triggerPx,
                    sz: closeSize,
                    reduceOnly: true
                )
            }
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
        if isRealMode {
            guard let pos = positions.first(where: { $0.id == id }) else { return }
            guard let refPrice = marketRefPrice(for: pos) else {
                errorMessage = "Missing mark price for \(pos.baseAsset)."
                return
            }
            let reverseSize = abs(pos.size) * 2.0
            guard reverseSize.isFinite, reverseSize > 0 else { return }
            let isBuy = !pos.side.isLong
            performSignedAction(successMessage: "Reverse position submitted") { signer, profile, pk in
                let limitPx = Self.slippageLimitPrice(refPrice: refPrice, isBuy: isBuy, slippageBps: profile.slippageBps)
                try await signer.placeOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: pos.baseAsset,
                    isBuy: isBuy,
                    limitPx: limitPx,
                    sz: reverseSize,
                    reduceOnly: false,
                    tif: .ioc
                )
            }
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
        if isRealMode {
            guard let target = openOrders.first(where: { $0.id == id }), let oid = target.exchangeOid else {
                errorMessage = "Missing exchange order id (oid)."
                return
            }
            performSignedAction(successMessage: "Order modified") { signer, profile, pk in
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
            }
            return
        }

        Task {
            let snap = await engine.modifyOrder(id: id, newPrice: newPrice, newSize: newSize)
            apply(snap)
            statusMessage = "Order modified"
        }
    }
}
