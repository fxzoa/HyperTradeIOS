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
        for i in markets.indices {
            let base = markets[i].baseAsset
            guard let ctx = contexts[base], ctx.markPx.isFinite, ctx.markPx > 0 else { continue }
            markets[i].markPrice = ctx.markPx
            markets[i].oraclePrice = ctx.oraclePx
            markets[i].volume24hUSDC = ctx.volume24hUSDC
            markets[i].openInterestUSDC = ctx.openInterestUSDC
            markets[i].fundingRatePercent = ctx.fundingRatePercent
            if ctx.prevDayPx.isFinite, ctx.prevDayPx > 0 {
                prevDayPrices[base] = ctx.prevDayPx
                let diff = ctx.markPx - ctx.prevDayPx
                markets[i].change24h = diff
                markets[i].change24hPercent = (diff / ctx.prevDayPx) * 100.0
            }
        }
        return currentSnapshot()
    }

    public func applyLiveMids(_ mids: [String: Double], tickSize: Double, updateOrderBook: Bool = true) -> TradingSnapshot {
        for i in markets.indices {
            let base = markets[i].baseAsset
            if let mid = mids[base], mid.isFinite, mid > 0 {
                markets[i].markPrice = mid
                markets[i].oraclePrice = mid
                if let prev = prevDayPrices[base], prev.isFinite, prev > 0 {
                    let diff = mid - prev
                    markets[i].change24h = diff
                    markets[i].change24hPercent = (diff / prev) * 100.0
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

    // MARK: - Seed Data

    public static func makeOrderBook(symbol: String, mid: Double, tickSize: Double) -> OrderBookSnapshot {
        let step = max(tickSize, 0.00001)
        let askSizes: [Double] = [14200, 11850, 9320, 6100, 3450]
        let bidSizes: [Double] = [4100, 7650, 10200, 13400, 15900]
        let maxSize = max(askSizes.max() ?? 1, bidSizes.max() ?? 1)

        let asks = (0..<5).reversed().map { i -> OrderBookLevel in
            let price = mid + Double(i + 1) * step
            let sz = askSizes[i]
            return OrderBookLevel(side: .short, price: price, sizeUSDC: sz, depthRatio: sz / maxSize)
        }
        let bids = (0..<5).map { i -> OrderBookLevel in
            let price = max(0.00001, mid - Double(i + 1) * step)
            let sz = bidSizes[i]
            return OrderBookLevel(side: .long, price: price, sizeUSDC: sz, depthRatio: sz / maxSize)
        }
        return OrderBookSnapshot(symbol: symbol, midPrice: mid, asks: asks, bids: bids)
    }

    public static func seedMarkets() -> [MarketTicker] {
        [
            MarketTicker(symbol: "INIT-USDC", baseAsset: "INIT", category: "Layer 1", maxLeverage: 3, markPrice: 0.22843, oraclePrice: 0.22851, volume24hUSDC: 42_180_000, openInterestUSDC: 19_420_000, fundingRatePercent: 0.0013, change24h: 0.02198, change24hPercent: 10.65, priceDecimals: 5, isFavorite: true),
            MarketTicker(symbol: "BTC-USDC", baseAsset: "BTC", category: "Layer 1", maxLeverage: 40, markPrice: 94281.8, oraclePrice: 94290.1, volume24hUSDC: 2_951_924_081, openInterestUSDC: 2_540_276_766, fundingRatePercent: 0.0013, change24h: 1245.5, change24hPercent: 1.34, priceDecimals: 1, isFavorite: true),
            MarketTicker(symbol: "ETH-USDC", baseAsset: "ETH", category: "Layer 1", maxLeverage: 25, markPrice: 1562.4, oraclePrice: 1562.9, volume24hUSDC: 984_112_000, openInterestUSDC: 612_400_000, fundingRatePercent: 0.0009, change24h: -24.8, change24hPercent: -1.56, priceDecimals: 2, isFavorite: true),
            MarketTicker(symbol: "SOL-USDC", baseAsset: "SOL", category: "Layer 1", maxLeverage: 20, markPrice: 184.62, oraclePrice: 184.70, volume24hUSDC: 521_440_000, openInterestUSDC: 298_000_000, fundingRatePercent: 0.0021, change24h: 7.42, change24hPercent: 4.19, priceDecimals: 2, isFavorite: false),
            MarketTicker(symbol: "VVV-USDC", baseAsset: "VVV", category: "AI", maxLeverage: 5, markPrice: 11.42, oraclePrice: 11.44, volume24hUSDC: 38_900_000, openInterestUSDC: 14_200_000, fundingRatePercent: -0.0042, change24h: -0.62, change24hPercent: -5.15, priceDecimals: 3, isFavorite: false),
            MarketTicker(symbol: "ZEC-USDC", baseAsset: "ZEC", category: "DeFi", maxLeverage: 10, markPrice: 54.18, oraclePrice: 54.21, volume24hUSDC: 26_150_000, openInterestUSDC: 11_800_000, fundingRatePercent: 0.0011, change24h: 1.93, change24hPercent: 3.69, priceDecimals: 2, isFavorite: false)
        ]
    }

    private static func seedPositions() -> [Position] {
        [
            Position(symbol: "INIT-USDC", baseAsset: "INIT", side: .short, leverage: 3, size: 9433, entryPrice: 0.23322, markPrice: 0.22764, liquidationPrice: 0.76892, fundingPaidUSDC: -120.00),
            Position(symbol: "BTC-USDC", baseAsset: "BTC", side: .long, leverage: 40, size: 3.12785, entryPrice: 93820.0, markPrice: 94281.8, liquidationPrice: 89110.0, fundingPaidUSDC: -18.42)
        ]
    }

    private static func seedOpenOrders() -> [OpenOrder] {
        [
            OpenOrder(symbol: "ETH-USDC", baseAsset: "ETH", side: .short, type: .limit, price: 1560.0, size: 6.6755),
            OpenOrder(symbol: "BTC-USDC", baseAsset: "BTC", side: .long, type: .limit, price: 91200.0, size: 0.15),
            OpenOrder(symbol: "ZEC-USDC", baseAsset: "ZEC", side: .short, type: .limit, price: 54.2, size: 120.0)
        ]
    }

    private static func seedOrderHistory() -> [OrderHistoryItem] {
        [
            OrderHistoryItem(baseAsset: "ENA", side: .long, type: .limit, price: 0.12397, filledSize: 16195, status: "Filled"),
            OrderHistoryItem(baseAsset: "BTC", side: .long, type: .limit, price: 93820.0, filledSize: 3.12785, status: "Filled"),
            OrderHistoryItem(baseAsset: "INIT", side: .short, type: .limit, price: 0.23322, filledSize: 9433, status: "Filled")
        ]
    }

    private static func seedTradeHistory() -> [TradeFill] {
        [
            TradeFill(symbol: "ENA-USDC", baseAsset: "ENA", side: .long, actionLabel: "Close Long", price: 0.12579, size: 16195, feeUSDC: 0.92, closedPnLUSDC: 11.91, role: "Maker"),
            TradeFill(symbol: "VVV-USDC", baseAsset: "VVV", side: .short, actionLabel: "Open Short", price: 11.42, size: 125.0, feeUSDC: 0.50, role: "Taker"),
            TradeFill(symbol: "INIT-USDC", baseAsset: "INIT", side: .short, actionLabel: "Open Short", price: 0.23322, size: 9433.0, feeUSDC: 0.77, role: "Maker")
        ]
    }

    private static func seedFundingHistory() -> [FundingPayment] {
        [
            FundingPayment(baseAsset: "FOGO", side: .short, ratePercent: -0.0087, paymentUSDC: -0.1951, positionSize: 1614139),
            FundingPayment(baseAsset: "ZEC", side: .short, ratePercent: 0.0125, paymentUSDC: 0.4210, positionSize: 3.87),
            FundingPayment(baseAsset: "INIT", side: .short, ratePercent: -0.0184, paymentUSDC: -0.3951, positionSize: 9433)
        ]
    }

    private static func seedCandles(basePrice: Double, timeframe: String) -> [Candle] {
        let now = Date()
        let intervalSec = Double(HyperliquidInfoClient.intervalMilliseconds(timeframe)) / 1000.0
        let volatility: Double = {
            switch timeframe {
            case "5m": return 0.003
            case "15m": return 0.006
            case "1H": return 0.012
            case "4H": return 0.022
            case "1D": return 0.04
            case "1W": return 0.075
            default: return 0.012
            }
        }()
        // Deterministic seed per timeframe so switching timeframes always produces visibly distinct shapes
        let tfSeed = Double(timeframe.unicodeScalars.reduce(0) { $0 + Int($1.value) })
        var price = basePrice * (1.0 - volatility * 3.0)
        let stepScale = max(basePrice * volatility, 0.0002)
        return (0..<40).map { i in
            let t = now.addingTimeInterval(Double(i - 40) * intervalSec)
            let wave = sin(Double(i) * 0.45 + tfSeed * 0.13) * 0.65 + cos(Double(i) * 0.21 + tfSeed * 0.07) * 0.35
            let drift = wave * stepScale + stepScale * 0.08
            let open = price
            let close = max(basePrice * 0.4, open + drift)
            let wickFactor = 0.25 + abs(sin(Double(i) * 0.9 + tfSeed)) * 0.55
            let high = max(open, close) + stepScale * wickFactor
            let low = max(basePrice * 0.35, min(open, close) - stepScale * (0.2 + (1.0 - wickFactor) * 0.45))
            let vol = (150_000 + abs(wave) * 650_000) * (intervalSec / 3600.0).clamped(to: 0.4...8.0)
            price = close
            return Candle(time: t, open: open, high: high, low: low, close: close, volume: vol)
        }
    }

    private static func seedFundingPoints() -> [FundingPoint] {
        let now = Date()
        var cumulative = 0.0
        return (0..<24).map { i in
            let t = now.addingTimeInterval(Double(i - 24) * 8 * 3600)
            let rate: Double
            if i == 16 {
                rate = 0.21
            } else if i % 4 == 0 {
                rate = -0.08
            } else {
                rate = Double.random(in: -0.04...0.02)
            }
            cumulative += rate * 25.0
            return FundingPoint(time: t, ratePercent: rate, cumulativePercent: cumulative)
        }
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
