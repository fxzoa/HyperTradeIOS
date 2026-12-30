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

    private func rejectUnsupportedRealAction(_ actionName: String) -> Bool {
        guard isRealMode else { return false }
        errorMessage = exchangeSigner == nil
            ? HyperliquidAPIError.signerNotConfigured.localizedDescription
            : "\(actionName) is not yet wired to /exchange in REAL mode."
        return true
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
        if rejectUnsupportedRealAction("Cancel All") { return }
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
            let marketMark = markets.first(where: { $0.baseAsset == pos.baseAsset })?.markPrice
            let refPrice: Double = {
                if let m = marketMark, m.isFinite, m > 0 { return m }
                return pos.markPrice
            }()
            guard refPrice.isFinite, refPrice > 0 else {
                errorMessage = "Missing mark price for \(pos.baseAsset)."
                return
            }
            let closeSize = abs(pos.size)
            guard closeSize.isFinite, closeSize > 0 else { return }
            let isBuy = !pos.side.isLong
            performSignedAction(successMessage: "Market close submitted") { signer, profile, pk in
                let slippage = min(0.05, Double(max(10, profile.slippageBps)) / 10_000.0)
                let limitPx = isBuy ? refPrice * (1.0 + slippage) : refPrice * (1.0 - slippage)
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
        if rejectUnsupportedRealAction("Trailing Stop") { return }
        Task {
            let snap = await engine.setTrailingStop(id: id, callbackPercent: callbackPercent)
            apply(snap)
            statusMessage = "Trailing stop order placed (\(TrimNumberFormatter.formatPercent(callbackPercent)))"
        }
    }

    public func reversePosition(id: UUID) {
        clearBanner()
        if rejectUnsupportedRealAction("Reverse Position") { return }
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
