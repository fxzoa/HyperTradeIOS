import Foundation

public struct TradingSnapshot: Sendable {
    public let markets: [MarketTicker]
    public let activeTicker: MarketTicker
    public let activeTimeframe: String
    public let orderBook: OrderBookSnapshot
    public let candles: [Candle]
    public let fundingPoints: [FundingPoint]
    public let positions: [Position]
    public let openOrders: [OpenOrder]
    public let orderHistory: [OrderHistoryItem]
    public let tradeHistory: [TradeFill]
    public let fundingHistory: [FundingPayment]
    public let balances: [AssetBalance]
    public let account: AccountSummary
}

/// Single Source of Truth for markets, positions, open orders, balances, and high-frequency ticks.
public actor TradingEngineActor {
    private var markets: [MarketTicker]
    private var activeSymbol: String
    private var activeTimeframe: String = "1H"
    private var orderBook: OrderBookSnapshot
    private var candleBuffer = RingBuffer<Candle>(capacity: 120)
    private var tickBuffer = RingBuffer<Double>(capacity: 512)
    private var fundingPoints: [FundingPoint]
    private var positions: [Position]
    private var openOrders: [OpenOrder]
    private var orderHistory: [OrderHistoryItem]
    private var tradeHistory: [TradeFill]
    private var fundingHistory: [FundingPayment]
    private var balances: [AssetBalance]
    private var availableUSDC: Double
    private var prevDayPrices: [String: Double] = [:]

    public init() {
        let seededMarkets = Self.seedMarkets()
        self.markets = seededMarkets
        let first = seededMarkets[0]
        self.activeSymbol = first.symbol
        self.orderBook = Self.makeOrderBook(symbol: first.symbol, mid: first.markPrice, tickSize: 0.001)
        self.fundingPoints = Self.seedFundingPoints()
        self.positions = Self.seedPositions()
        self.openOrders = Self.seedOpenOrders()
        self.orderHistory = Self.seedOrderHistory()
        self.tradeHistory = Self.seedTradeHistory()
        self.fundingHistory = Self.seedFundingHistory()
        self.balances = [
            AssetBalance(asset: "USDC", total: 11221.74, usdcValue: 11221.74),
            AssetBalance(asset: "HYPE", total: 0.02, usdcValue: 0.65),
            AssetBalance(asset: "MAX", total: 0.0, usdcValue: 0.0)
        ]
        self.availableUSDC = 1397.33

        for candle in Self.seedCandles(basePrice: first.markPrice, timeframe: activeTimeframe) {
            candleBuffer.append(candle)
        }
        tickBuffer.append(first.markPrice)
    }

    private var activeTicker: MarketTicker {
        markets.first(where: { $0.symbol == activeSymbol }) ?? markets[0]
    }

    public func currentSnapshot() -> TradingSnapshot {
        TradingSnapshot(
            markets: markets,
            activeTicker: activeTicker,
            activeTimeframe: activeTimeframe,
            orderBook: orderBook,
            candles: candleBuffer.snapshot(),
            fundingPoints: fundingPoints,
            positions: positions,
            openOrders: openOrders,
            orderHistory: orderHistory,
            tradeHistory: tradeHistory,
            fundingHistory: fundingHistory,
            balances: balances,
            account: computeAccountSummary()
        )
    }

    public func selectMarket(symbol: String, tickSize: Double) -> TradingSnapshot {
        guard let idx = markets.firstIndex(where: { $0.symbol == symbol }) else {
            return currentSnapshot()
        }
        activeSymbol = symbol
        let selected = markets[idx]
        orderBook = Self.makeOrderBook(symbol: selected.symbol, mid: selected.markPrice, tickSize: tickSize)
        candleBuffer.clear()
        for candle in Self.seedCandles(basePrice: selected.markPrice, timeframe: activeTimeframe) {
            candleBuffer.append(candle)
        }
        tickBuffer.clear()
        tickBuffer.append(selected.markPrice)
        return currentSnapshot()
    }

    public func selectTimeframe(_ timeframe: String) -> TradingSnapshot {
        activeTimeframe = timeframe
        let selected = activeTicker
        candleBuffer.clear()
        for candle in Self.seedCandles(basePrice: selected.markPrice, timeframe: timeframe) {
            candleBuffer.append(candle)
        }
        return currentSnapshot()
    }

    public func replaceCandles(_ newCandles: [Candle], timeframe: String) -> TradingSnapshot {
        guard !newCandles.isEmpty, timeframe == activeTimeframe else {
            return currentSnapshot()
        }
        candleBuffer.clear()
        for candle in newCandles {
            candleBuffer.append(candle)
        }
        return currentSnapshot()
    }

    public func applyLiveAccount(_ live: LiveAccountSnapshot) -> TradingSnapshot {
        // Preserve existing Position UUIDs and latest WS markPrice to avoid collapsing
        // expanded cards or briefly resetting unrealized PnL to 0.
        let existingPositionsByKey = Dictionary(
            uniqueKeysWithValues: self.positions.map { ("\($0.symbol)-\($0.side.rawValue)", $0) }
        )
        self.positions = live.positions.map { incoming in
            let key = "\(incoming.symbol)-\(incoming.side.rawValue)"
            let existing = existingPositionsByKey[key]
            let marketMark = self.markets.first(where: { $0.baseAsset == incoming.baseAsset })?.markPrice
            let resolvedMark: Double = {
                if let m = marketMark, m.isFinite, m > 0 { return m }
                if let e = existing?.markPrice, e.isFinite, e > 0 { return e }
                return incoming.markPrice
            }()
            return Position(
                id: existing?.id ?? incoming.id,
                symbol: incoming.symbol,
                baseAsset: incoming.baseAsset,
                side: incoming.side,
                leverage: incoming.leverage,
                marginMode: incoming.marginMode,
                size: incoming.size,
                entryPrice: incoming.entryPrice,
                markPrice: resolvedMark,
                liquidationPrice: incoming.liquidationPrice,
                fundingPaidUSDC: incoming.fundingPaidUSDC,
                takeProfit: incoming.takeProfit,
                stopLoss: incoming.stopLoss
            )
        }

        // Preserve existing OpenOrder UUIDs by exchange oid so expanded rows stay open.
        let existingOrdersByOid = Dictionary(
            self.openOrders.compactMap { order -> (Int64, UUID)? in
                guard let oid = order.exchangeOid else { return nil }
                return (oid, order.id)
            },
            uniquingKeysWith: { first, _ in first }
        )
        self.openOrders = live.openOrders.map { incoming in
            guard let oid = incoming.exchangeOid, let stableId = existingOrdersByOid[oid] else {
                return incoming
            }
            return OpenOrder(
                id: stableId,
                symbol: incoming.symbol,
                baseAsset: incoming.baseAsset,
                side: incoming.side,
                type: incoming.type,
                price: incoming.price,
                size: incoming.size,
                reduceOnly: incoming.reduceOnly,
                tif: incoming.tif,
                triggerPrice: incoming.triggerPrice,
                createdAt: incoming.createdAt,
                exchangeOid: incoming.exchangeOid
            )
        }

        self.availableUSDC = live.withdrawableUSDC
        if let idx = self.balances.firstIndex(where: { $0.asset == "USDC" }) {
            self.balances[idx].total = live.accountValueUSDC
            self.balances[idx].usdcValue = live.accountValueUSDC
        } else {
            self.balances.insert(AssetBalance(asset: "USDC", total: live.accountValueUSDC, usdcValue: live.accountValueUSDC), at: 0)
        }
        return currentSnapshot()
    }

    public func applyMarketContexts(_ contexts: [String: MarketContextSnapshot]) -> TradingSnapshot {
        var existingByBase = Dictionary(
            uniqueKeysWithValues: markets.enumerated().map { ($0.element.baseAsset, $0.offset) }
        )

        for (base, ctx) in contexts {
            guard ctx.markPx.isFinite, ctx.markPx > 0 else { continue }
            if ctx.prevDayPx.isFinite, ctx.prevDayPx > 0 {
                prevDayPrices[base] = ctx.prevDayPx
            }
            let daily = dailyChange(base: base, markPx: ctx.markPx)

            if let i = existingByBase[base] {
                markets[i].markPrice = ctx.markPx
                markets[i].oraclePrice = ctx.oraclePx
                markets[i].volume24hUSDC = ctx.volume24hUSDC
                markets[i].openInterestUSDC = ctx.openInterestUSDC
                markets[i].fundingRatePercent = ctx.fundingRatePercent
                if let maxLev = ctx.maxLeverage, maxLev > 0 {
                    markets[i].maxLeverage = maxLev
                }
                if let daily {
                    markets[i].change24h = daily.change24h
                    markets[i].change24hPercent = daily.change24hPercent
                }
            } else if !ctx.isDelisted {
                markets.append(
                    Self.makeMarketTicker(
                        from: ctx,
                        change24h: daily?.change24h ?? 0,
                        change24hPercent: daily?.change24hPercent ?? 0
                    )
                )
                existingByBase[base] = markets.count - 1
            }
        }

        markets.sort {
            if $0.volume24hUSDC != $1.volume24hUSDC {
                return $0.volume24hUSDC > $1.volume24hUSDC
            }
            return $0.symbol < $1.symbol
        }
        return currentSnapshot()
    }

    private func dailyChange(base: String, markPx: Double) -> (change24h: Double, change24hPercent: Double)? {
        guard let prev = prevDayPrices[base], prev.isFinite, prev > 0 else { return nil }
        let diff = markPx - prev
        return (diff, (diff / prev) * 100.0)
    }

    private static func makeMarketTicker(
        from ctx: MarketContextSnapshot,
        change24h: Double,
        change24hPercent: Double
    ) -> MarketTicker {
        MarketTicker(
            symbol: "\(ctx.coin)-USDC",
            baseAsset: ctx.coin,
            category: "Perp",
            maxLeverage: max(1, ctx.maxLeverage ?? 1),
            markPrice: ctx.markPx,
            oraclePrice: ctx.oraclePx,
            volume24hUSDC: ctx.volume24hUSDC,
            openInterestUSDC: ctx.openInterestUSDC,
            fundingRatePercent: ctx.fundingRatePercent,
            change24h: change24h,
            change24hPercent: change24hPercent,
            priceDecimals: HyperliquidExchangeSigner.priceDecimals(for: ctx.markPx, szDecimals: ctx.szDecimals ?? 2),
            isFavorite: false
        )
    }

    public func applyLiveMids(_ mids: [String: Double], tickSize: Double, updateOrderBook: Bool = true) -> TradingSnapshot {
        for i in markets.indices {
            let base = markets[i].baseAsset
            if let mid = mids[base], mid.isFinite, mid > 0 {
                markets[i].markPrice = mid
                markets[i].oraclePrice = mid
                if let daily = dailyChange(base: base, markPx: mid) {
                    markets[i].change24h = daily.change24h
                    markets[i].change24hPercent = daily.change24hPercent
                }
            }
        }
        let ticker = activeTicker
        if updateOrderBook {
            orderBook = Self.makeOrderBook(symbol: ticker.symbol, mid: ticker.markPrice, tickSize: tickSize)
        }
        for i in positions.indices {
            if let mid = mids[positions[i].baseAsset], mid.isFinite, mid > 0 {
                positions[i].markPrice = mid
            }
        }
        // Update active chart's latest candle in real time
        if let mid = mids[ticker.baseAsset], mid.isFinite, mid > 0 {
            var currentCandles = candleBuffer.snapshot()
            if let last = currentCandles.popLast() {
                let updated = Candle(
                    time: last.time,
                    open: last.open,
                    high: max(last.high, mid),
                    low: min(last.low, mid),
                    close: mid,
                    volume: last.volume
                )
                candleBuffer.append(updated)
            }
        }
        return currentSnapshot()
    }

    public func applyLiveOrderBook(_ snapshot: OrderBookSnapshot) -> TradingSnapshot {
        guard snapshot.symbol == activeSymbol else {
            return currentSnapshot()
        }
        orderBook = snapshot
        return currentSnapshot()
    }

    public func toggleFavorite(symbol: String) -> TradingSnapshot {
        if let idx = markets.firstIndex(where: { $0.symbol == symbol }) {
            markets[idx].isFavorite.toggle()
        }
        return currentSnapshot()
    }

    public func applyMarketTick(markPrice: Double, tickSize: Double = 0.001) -> TradingSnapshot {
        guard markPrice.isFinite, markPrice > 0 else { return currentSnapshot() }

        if let idx = markets.firstIndex(where: { $0.symbol == activeSymbol }) {
            let oldPrice = markets[idx].markPrice
            let delta = markPrice - oldPrice
            markets[idx].markPrice = markPrice
            markets[idx].oraclePrice = markPrice * 1.0002
            if let prev = prevDayPrices[markets[idx].baseAsset], prev.isFinite, prev > 0 {
                let diff = markPrice - prev
                markets[idx].change24h = diff
                markets[idx].change24hPercent = (diff / prev) * 100.0
            } else {
                markets[idx].change24h += delta
                let base = max(markPrice - markets[idx].change24h, 0.0001)
                markets[idx].change24hPercent = (markets[idx].change24h / base) * 100.0
            }
        }

        let ticker = activeTicker
        tickBuffer.append(markPrice)
        orderBook = Self.makeOrderBook(symbol: ticker.symbol, mid: markPrice, tickSize: tickSize)

        for i in positions.indices where positions[i].symbol == ticker.symbol {
            positions[i].markPrice = markPrice
        }

        var currentCandles = candleBuffer.snapshot()
        if let last = currentCandles.popLast() {
            let updated = Candle(
                time: last.time,
                open: last.open,
                high: max(last.high, markPrice),
                low: min(last.low, markPrice),
                close: markPrice,
                volume: last.volume + Double.random(in: 2500...18000)
            )
            candleBuffer.append(updated)
        }

        return currentSnapshot()
    }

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
                feeUSDC: fillPrice * effectiveSize * 0.00035,
                role: "Taker"
            )
            tradeHistory.insert(fill, at: 0)
            orderHistory.insert(
                OrderHistoryItem(baseAsset: ticker.baseAsset, side: side, type: .market, price: fillPrice, filledSize: effectiveSize, status: "Filled"),
                at: 0
            )
            if reduceOnly, let oppositeIdx = positions.firstIndex(where: { $0.symbol == ticker.symbol && $0.side != side }) {
                let remaining = positions[oppositeIdx].size - effectiveSize
                if remaining <= 0.00001 {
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
        availableUSDC = max(0, availableUSDC + pos.marginUSDC + realised)
        if let bIdx = balances.firstIndex(where: { $0.asset == "USDC" }) {
            balances[bIdx].total = max(0, balances[bIdx].total + realised)
            balances[bIdx].usdcValue = balances[bIdx].total
        }
        tradeHistory.insert(
            TradeFill(
                symbol: pos.symbol,
                baseAsset: pos.baseAsset,
                side: pos.side == .long ? .short : .long,
                actionLabel: pos.side == .long ? "Close Long" : "Close Short",
                price: pos.markPrice,
                size: pos.size,
                feeUSDC: pos.positionValueUSDC * 0.00035,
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
        availableUSDC = max(0, availableUSDC + realised)
        if let bIdx = balances.firstIndex(where: { $0.asset == "USDC" }) {
            balances[bIdx].total = max(0, balances[bIdx].total + realised)
            balances[bIdx].usdcValue = balances[bIdx].total
        }
        let opposite: TradeSide = pos.side == .long ? .short : .long
        let fill = TradeFill(
            symbol: pos.symbol,
            baseAsset: pos.baseAsset,
            side: opposite,
            actionLabel: opposite == .long ? "Reverse Long" : "Reverse Short",
            price: pos.markPrice,
            size: pos.size,
            feeUSDC: pos.positionValueUSDC * 0.0007,
            closedPnLUSDC: realised,
            role: "Taker"
        )
        tradeHistory.insert(fill, at: 0)
        orderHistory.insert(
            OrderHistoryItem(baseAsset: pos.baseAsset, side: opposite, type: .market, price: pos.markPrice, filledSize: pos.size * 2, status: "Filled"),
            at: 0
        )
        let liq = opposite == .long ? pos.markPrice * 0.72 : pos.markPrice * 1.35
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
            let liq = fill.side == .long ? fill.price * 0.72 : fill.price * 1.35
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

    private func computeAccountSummary() -> AccountSummary {
        let totalUnrealized = positions.reduce(0.0) { $0 + $1.unrealizedPnL }
        let totalMaint = positions.reduce(0.0) { $0 + ($1.marginUSDC * 0.5) }
        let usdcBalance = balances.first(where: { $0.asset == "USDC" })?.usdcValue ?? 0
        let portfolio = max(0, usdcBalance + totalUnrealized)
        let ratio = portfolio > 0 ? min(100, (totalMaint / portfolio) * 100.0) : 0
        let totalNotional = positions.reduce(0.0) { $0 + $1.positionValueUSDC }
        let effLev = portfolio > 0 ? totalNotional / portfolio : 0

        return AccountSummary(
            unifiedAccountRatioPercent: ratio,
            portfolioValueUSDC: portfolio,
            unrealizedPnLUSDC: totalUnrealized,
            maintMarginUSDC: totalMaint,
            unifiedLeverage: effLev,
            availableUSDC: availableUSDC
        )
    }
}
