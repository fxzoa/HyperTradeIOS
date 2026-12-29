import Foundation

extension TradingStore {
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
}
