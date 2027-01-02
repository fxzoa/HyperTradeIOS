import Foundation

extension TradingStore {
    // MARK: - Orders & Positions

    nonisolated static func outcomeMessage(
        _ outcome: ExchangeOrderOutcome,
        requestedSize: Double?,
        language: AppLanguage
    ) -> String {
        switch outcome {
        case .filled(let totalSz, let avgPx):
            let filled = TrimNumberFormatter.format(totalSz, maxDecimals: 8)
            let requested = requestedSize.map { " / \(TrimNumberFormatter.format($0, maxDecimals: 5))" } ?? ""
            return "\(L10n.text(.orderFilled, lang: language)): \(filled)\(requested) @ \(TrimNumberFormatter.format(avgPx, maxDecimals: 6))"
        case .resting:
            return L10n.text(.orderResting, lang: language)
        case .success:
            return L10n.text(.orderCanceled, lang: language)
        case .unconfirmed:
            return L10n.text(.orderUnconfirmed, lang: language)
        }
    }

    /// A registered wallet whose key cannot be read must not fall through to the simulator,
    /// which would report success although nothing reaches the exchange.
    private func rejectsAsKeyUnavailable() -> Bool {
        guard walletProfile != nil, !cachedHasPrivateKey else { return false }
        errorMessage = t(.keyUnavailable)
        return true
    }

    /// Runs one signed action at a time and resyncs the account before the next one is accepted.
    private func performSignedAction(
        _ action: @escaping (any HyperliquidExchangeSigning, WalletProfile, String) async throws -> String
    ) {
        guard let profile = walletProfile else { return }
        guard let signer = exchangeSigner else {
            errorMessage = HyperliquidAPIError.signerNotConfigured.localizedDescription
            return
        }
        guard !isSubmitting else {
            errorMessage = t(.submitInProgress)
            return
        }
        isSubmitting = true
        accountEpoch += 1
        lastAccountSyncAt = nil
        Task {
            var success: String?
            var failure: String?
            do {
                guard let pk = try walletStore.loadPrivateKey(for: profile) else {
                    throw WalletValidationError.invalidPrivateKey
                }
                success = try await action(signer, profile, pk)
            } catch HyperliquidSignerError.outcomeUnknown(let detail) {
                failure = "\(t(.resultUnknown)) (\(detail))"
            } catch {
                failure = error.localizedDescription
            }
            statusMessage = success
            errorMessage = failure

            accountEpoch += 1
            if await !syncAccountAfterAction(profile: profile) {
                errorMessage = [failure ?? success, t(.syncFailed)].compactMap { $0 }.joined(separator: " / ")
            }
            isSubmitting = false
        }
    }

    public func submitOrder(_ request: OrderRequest) {
        clearBanner()
        guard !rejectsAsKeyUnavailable() else { return }
        let signingProfile = isRealMode ? walletProfile : nil
        guard request.walletAddress == signingProfile?.walletAddress,
              request.network == signingProfile?.network else {
            errorMessage = t(.walletChanged)
            return
        }

        if signingProfile != nil {
            // A market order's size and limit come from the live price, so it must be current.
            guard request.type == .limit || request.reduceOnly || isMarketDataFresh else {
                errorMessage = t(.dataStale)
                return
            }
            let language = language
            performSignedAction { signer, profile, pk in
                let outcome = try await signer.placeOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: request.coin,
                    isBuy: request.side.isLong,
                    limitPx: request.limitPx,
                    sz: request.size,
                    reduceOnly: request.reduceOnly,
                    tif: request.tif
                )
                return Self.outcomeMessage(outcome, requestedSize: request.size, language: language)
            }
            return
        }

        guard request.coin == activeTicker.baseAsset else { return }
        Task {
            let snap = await engine.placeOrder(
                side: request.side,
                type: request.type,
                price: request.limitPx,
                size: request.size,
                reduceOnly: request.reduceOnly,
                tif: request.tif
            )
            apply(snap)
            statusMessage = "Order placed"
        }
    }

    public func cancelOrder(id: UUID) {
        clearBanner()
        guard !rejectsAsKeyUnavailable() else { return }
        if isRealMode {
            guard let target = openOrders.first(where: { $0.id == id }), let oid = target.exchangeOid else {
                errorMessage = "Missing exchange order id (oid)."
                return
            }
            let language = language
            performSignedAction { signer, profile, pk in
                let outcome = try await signer.cancelOrder(profile: profile, privateKey: pk, coin: target.baseAsset, oid: oid)
                return Self.outcomeMessage(outcome, requestedSize: nil, language: language)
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
        guard !rejectsAsKeyUnavailable() else { return }
        if isRealMode {
            let targets = openOrders.compactMap { order -> (coin: String, oid: Int64)? in
                guard let oid = order.exchangeOid else { return nil }
                return (order.baseAsset, oid)
            }
            guard !targets.isEmpty else {
                statusMessage = "No open orders to cancel."
                return
            }
            let label = t(.cancelAllResult)
            let unconfirmed = t(.orderUnconfirmed)
            performSignedAction { signer, profile, pk in
                var canceled = 0
                var rejection: String?
                func summary() -> String { "\(label): \(canceled) / \(targets.count)" }
                for target in targets {
                    do {
                        let outcome = try await signer.cancelOrder(profile: profile, privateKey: pk, coin: target.coin, oid: target.oid)
                        if outcome == .success { canceled += 1 }
                    } catch HyperliquidSignerError.exchangeRejected(let message) {
                        // One order that is already gone must not leave the others open.
                        rejection = message
                    } catch HyperliquidSignerError.outcomeUnknown(let detail) {
                        throw HyperliquidSignerError.outcomeUnknown("\(summary()) — \(detail)")
                    }
                }
                if let rejection {
                    throw HyperliquidSignerError.exchangeRejected("\(summary()) — \(rejection)")
                }
                return canceled == targets.count ? summary() : "\(summary()) — \(unconfirmed)"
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
        guard !rejectsAsKeyUnavailable() else { return }
        if isRealMode {
            guard let pos = positions.first(where: { $0.id == id }) else {
                errorMessage = t(.positionGone)
                return
            }
            guard let refPrice = referencePrice(for: pos) else {
                errorMessage = "Missing mark price for \(pos.baseAsset)."
                return
            }
            let closeSize = abs(pos.size)
            guard closeSize.isFinite, closeSize > 0 else { return }
            let isBuy = !pos.side.isLong
            let language = language
            performSignedAction { signer, profile, pk in
                let limitPx = OrderRequest.slippageLimitPrice(refPrice: refPrice, isBuy: isBuy, slippageBps: profile.slippageBps)
                let outcome = try await signer.placeOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: pos.baseAsset,
                    isBuy: isBuy,
                    limitPx: limitPx,
                    sz: closeSize,
                    reduceOnly: true,
                    tif: .ioc
                )
                return Self.outcomeMessage(outcome, requestedSize: closeSize, language: language)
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
        guard !rejectsAsKeyUnavailable() else { return }
        if isRealMode {
            guard let pos = positions.first(where: { $0.id == id }) else {
                errorMessage = t(.positionGone)
                return
            }
            let closeSize = min(size, abs(pos.size))
            let language = language
            performSignedAction { signer, profile, pk in
                let outcome = try await signer.placeOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: pos.baseAsset,
                    isBuy: !pos.side.isLong,
                    limitPx: price,
                    sz: closeSize,
                    reduceOnly: true,
                    tif: .gtc
                )
                return Self.outcomeMessage(outcome, requestedSize: closeSize, language: language)
            }
            return
        }

        Task {
            let snap = await engine.limitClosePosition(id: id, price: price, size: size)
            apply(snap)
            statusMessage = "Limit close order placed"
        }
    }

    /// A fixed stop-market order (it does not trail). `triggerPx` is the value the sheet displayed;
    /// `callbackPercent` drives the simulation only.
    public func placeStopOrder(id: UUID, triggerPx: Double, callbackPercent: Double) {
        clearBanner()
        guard !rejectsAsKeyUnavailable() else { return }
        if isRealMode {
            guard callbackPercent.isFinite, callbackPercent > 0, callbackPercent < 50 else {
                errorMessage = "Invalid stop callback percent."
                return
            }
            guard let pos = positions.first(where: { $0.id == id }) else {
                errorMessage = t(.positionGone)
                return
            }
            guard let refPrice = referencePrice(for: pos) else {
                errorMessage = "Missing mark price for \(pos.baseAsset)."
                return
            }
            guard triggerPx.isFinite, triggerPx > 0,
                  pos.side.isLong ? triggerPx < refPrice : triggerPx > refPrice else {
                errorMessage = t(.stopWrongSide)
                return
            }
            let closeSize = abs(pos.size)
            guard closeSize.isFinite, closeSize > 0 else { return }
            let isBuy = !pos.side.isLong
            let accepted = t(.stopAccepted)
            let language = language
            performSignedAction { signer, profile, pk in
                let outcome = try await signer.placeTriggerStopOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: pos.baseAsset,
                    isBuy: isBuy,
                    triggerPx: triggerPx,
                    sz: closeSize,
                    reduceOnly: true
                )
                if case .resting = outcome { return accepted }
                return Self.outcomeMessage(outcome, requestedSize: closeSize, language: language)
            }
            return
        }
        Task {
            let snap = await engine.setTrailingStop(id: id, callbackPercent: callbackPercent)
            apply(snap)
            statusMessage = "Stop order placed (\(TrimNumberFormatter.formatPercent(callbackPercent)))"
        }
    }

    /// `confirmedSize` is the size shown in the confirmation. Reverse is not reduce-only, so
    /// acting on a different or outdated size would open an unintended position.
    public func reversePosition(id: UUID, confirmedSize: Double) {
        clearBanner()
        guard !rejectsAsKeyUnavailable() else { return }
        if isRealMode {
            guard let pos = positions.first(where: { $0.id == id }) else {
                errorMessage = t(.positionGone)
                return
            }
            guard abs(abs(pos.size) - abs(confirmedSize)) <= abs(confirmedSize) * 1e-9 else {
                errorMessage = t(.positionChanged)
                return
            }
            guard isMarketDataFresh, isAccountFresh else {
                errorMessage = t(.dataStale)
                return
            }
            guard let refPrice = referencePrice(for: pos) else {
                errorMessage = "Missing mark price for \(pos.baseAsset)."
                return
            }
            let reverseSize = abs(pos.size) * 2.0
            guard reverseSize.isFinite, reverseSize > 0 else { return }
            let isBuy = !pos.side.isLong
            let language = language
            performSignedAction { signer, profile, pk in
                let limitPx = OrderRequest.slippageLimitPrice(refPrice: refPrice, isBuy: isBuy, slippageBps: profile.slippageBps)
                let outcome = try await signer.placeOrder(
                    profile: profile,
                    privateKey: pk,
                    coin: pos.baseAsset,
                    isBuy: isBuy,
                    limitPx: limitPx,
                    sz: reverseSize,
                    reduceOnly: false,
                    tif: .ioc
                )
                return Self.outcomeMessage(outcome, requestedSize: reverseSize, language: language)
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
        guard !rejectsAsKeyUnavailable() else { return }
        if isRealMode {
            // The official documentation does not show what `modify` answers, so it is not sent.
            errorMessage = t(.modifyUnsupported)
            return
        }

        Task {
            let snap = await engine.modifyOrder(id: id, newPrice: newPrice, newSize: newSize)
            apply(snap)
            statusMessage = "Order modified"
        }
    }
}
