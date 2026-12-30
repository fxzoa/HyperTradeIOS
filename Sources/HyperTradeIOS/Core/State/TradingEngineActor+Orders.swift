import Foundation

private enum SimulatedOrderConfig {
    static let takerFeeRate: Double = 0.00035
    static let reverseRoundTripFeeRate: Double = 0.0007
    static let minimumRemainingPositionSize: Double = 0.00001
}

extension TradingEngineActor {
    // MARK: - Orders & Positions

    public func placeOrder(
        side: TradeSide,
        type: OrderType,
        price: Double,
        size: Double,
        reduceOnly: Bool,
        tif: TimeInForce
    ) -> TradingSnapshot {
        guard size.isFinite, size > 0, price.isFinite, price > 0 else {
            return currentSnapshot()
        }
        let ticker = activeTicker
        var effectiveSize = size

        if reduceOnly {
            // Only allow orders that reduce an existing opposite-side position for the active symbol.
            guard let oppositeIdx = positions.firstIndex(where: { $0.symbol == ticker.symbol && $0.side != side }) else {
                return currentSnapshot()
            }
            effectiveSize = min(size, abs(positions[oppositeIdx].size))
            guard effectiveSize > 0 else {
                return currentSnapshot()
            }
        }

        if type == .market {
            let fillPrice = ticker.markPrice
            let fill = TradeFill(
                symbol: ticker.symbol,
                baseAsset: ticker.baseAsset,
                side: side,
                actionLabel: side == .long ? "Open Long" : "Open Short",
                price: fillPrice,
                size: effectiveSize,
                feeUSDC: fillPrice * effectiveSize * SimulatedOrderConfig.takerFeeRate,
                role: "Taker"
            )
            tradeHistory.insert(fill, at: 0)
            orderHistory.insert(
                OrderHistoryItem(baseAsset: ticker.baseAsset, side: side, type: .market, price: fillPrice, filledSize: effectiveSize, status: "Filled"),
                at: 0
            )
            if reduceOnly, let oppositeIdx = positions.firstIndex(where: { $0.symbol == ticker.symbol && $0.side != side }) {
                let remaining = positions[oppositeIdx].size - effectiveSize
                if remaining <= SimulatedOrderConfig.minimumRemainingPositionSize {
                    positions.remove(at: oppositeIdx)
                } else {
                    positions[oppositeIdx].size = remaining
                }
            } else {
                applyFillToPositions(fill: fill, leverage: ticker.maxLeverage)
            }
        } else {
            let order = OpenOrder(
                symbol: ticker.symbol,
                baseAsset: ticker.baseAsset,
                side: side,
                type: type,
                price: price,
                size: effectiveSize,
                reduceOnly: reduceOnly,
                tif: tif
            )
            openOrders.insert(order, at: 0)
        }
        return currentSnapshot()
    }

    public func cancelOrder(id: UUID) -> TradingSnapshot {
        if let removed = openOrders.first(where: { $0.id == id }) {
            orderHistory.insert(
                OrderHistoryItem(baseAsset: removed.baseAsset, side: removed.side, type: removed.type, price: removed.price, filledSize: 0, status: "Canceled"),
                at: 0
            )
        }
        openOrders.removeAll { $0.id == id }
        return currentSnapshot()
    }

    public func cancelAllOrders() -> TradingSnapshot {
        for order in openOrders {
            orderHistory.insert(
                OrderHistoryItem(baseAsset: order.baseAsset, side: order.side, type: order.type, price: order.price, filledSize: 0, status: "Canceled"),
                at: 0
            )
        }
        openOrders.removeAll()
        return currentSnapshot()
    }

    public func closePosition(id: UUID) -> TradingSnapshot {
        guard let idx = positions.firstIndex(where: { $0.id == id }) else {
            return currentSnapshot()
        }
        let pos = positions.remove(at: idx)
        let realised = pos.unrealizedPnL
        applyRealisedPnL(realised, marginReturned: pos.marginUSDC)
        tradeHistory.insert(
            TradeFill(
                symbol: pos.symbol,
                baseAsset: pos.baseAsset,
                side: pos.side == .long ? .short : .long,
                actionLabel: pos.side == .long ? "Close Long" : "Close Short",
                price: pos.markPrice,
                size: pos.size,
                feeUSDC: pos.positionValueUSDC * SimulatedOrderConfig.takerFeeRate,
                closedPnLUSDC: realised,
                role: "Taker"
            ),
            at: 0
        )
        return currentSnapshot()
    }

    public func limitClosePosition(id: UUID, price: Double, size: Double) -> TradingSnapshot {
        guard price.isFinite, price > 0, size.isFinite, size > 0,
              let pos = positions.first(where: { $0.id == id }) else {
            return currentSnapshot()
        }
        let closeSize = min(size, abs(pos.size))
        let order = OpenOrder(
            symbol: pos.symbol,
            baseAsset: pos.baseAsset,
            side: pos.side == .long ? .short : .long,
            type: .limit,
            price: price,
            size: closeSize,
            reduceOnly: true,
            tif: .gtc
        )
        openOrders.insert(order, at: 0)
        return currentSnapshot()
    }

    public func setTrailingStop(id: UUID, callbackPercent: Double) -> TradingSnapshot {
        guard callbackPercent.isFinite, callbackPercent > 0, callbackPercent < 50,
              let pos = positions.first(where: { $0.id == id }) else {
            return currentSnapshot()
        }
        let triggerPx = pos.side == .long
            ? pos.markPrice * (1.0 - callbackPercent / 100.0)
            : pos.markPrice * (1.0 + callbackPercent / 100.0)
        let order = OpenOrder(
            symbol: pos.symbol,
            baseAsset: pos.baseAsset,
            side: pos.side == .long ? .short : .long,
            type: .limit,
            price: triggerPx,
            size: abs(pos.size),
            reduceOnly: true,
            tif: .gtc,
            triggerPrice: triggerPx
        )
        openOrders.insert(order, at: 0)
        return currentSnapshot()
    }

    public func reversePosition(id: UUID) -> TradingSnapshot {
        guard let idx = positions.firstIndex(where: { $0.id == id }) else {
            return currentSnapshot()
        }
        let pos = positions.remove(at: idx)
        let realised = pos.unrealizedPnL
        applyRealisedPnL(realised)
        let opposite: TradeSide = pos.side == .long ? .short : .long
        let fill = TradeFill(
            symbol: pos.symbol,
            baseAsset: pos.baseAsset,
            side: opposite,
            actionLabel: opposite == .long ? "Reverse Long" : "Reverse Short",
            price: pos.markPrice,
            size: pos.size,
            feeUSDC: pos.positionValueUSDC * SimulatedOrderConfig.reverseRoundTripFeeRate,
            closedPnLUSDC: realised,
            role: "Taker"
        )
        tradeHistory.insert(fill, at: 0)
        orderHistory.insert(
            OrderHistoryItem(baseAsset: pos.baseAsset, side: opposite, type: .market, price: pos.markPrice, filledSize: pos.size * 2, status: "Filled"),
            at: 0
        )
        let liq = Position.estimatedLiquidationPrice(entryPrice: pos.markPrice, side: opposite)
        positions.insert(
            Position(
                symbol: pos.symbol,
                baseAsset: pos.baseAsset,
                side: opposite,
                leverage: pos.leverage,
                marginMode: pos.marginMode,
                size: pos.size,
                entryPrice: pos.markPrice,
                markPrice: pos.markPrice,
                liquidationPrice: liq,
                fundingPaidUSDC: 0
            ),
            at: idx
        )
        return currentSnapshot()
    }

    public func modifyOrder(id: UUID, newPrice: Double, newSize: Double) -> TradingSnapshot {
        guard newPrice.isFinite, newPrice > 0, newSize.isFinite, newSize > 0,
              let idx = openOrders.firstIndex(where: { $0.id == id }) else {
            return currentSnapshot()
        }
        openOrders[idx].price = newPrice
        openOrders[idx].size = newSize
        return currentSnapshot()
    }

    private func applyFillToPositions(fill: TradeFill, leverage: Int) {
        if let idx = positions.firstIndex(where: { $0.symbol == fill.symbol && $0.side == fill.side }) {
            let existing = positions[idx]
            let newSize = existing.size + fill.size
            let weightedEntry = ((existing.entryPrice * existing.size) + (fill.price * fill.size)) / max(newSize, 0.0001)
            positions[idx].size = newSize
            positions[idx].entryPrice = weightedEntry
            positions[idx].markPrice = fill.price
        } else {
            let liq = Position.estimatedLiquidationPrice(entryPrice: fill.price, side: fill.side)
            positions.insert(
                Position(
                    symbol: fill.symbol,
                    baseAsset: fill.baseAsset,
                    side: fill.side,
                    leverage: leverage,
                    size: fill.size,
                    entryPrice: fill.price,
                    markPrice: fill.price,
                    liquidationPrice: liq,
                    fundingPaidUSDC: 0
                ),
                at: 0
            )
        }
    }

    private func applyRealisedPnL(_ realised: Double, marginReturned: Double = 0) {
        availableUSDC = max(0, availableUSDC + marginReturned + realised)
        if let bIdx = balances.firstIndex(where: { $0.asset == "USDC" }) {
            balances[bIdx].total = max(0, balances[bIdx].total + realised)
            balances[bIdx].usdcValue = balances[bIdx].total
        }
    }
}
