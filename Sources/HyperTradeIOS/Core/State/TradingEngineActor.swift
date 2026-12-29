import Foundation

public struct TradingSnapshot: Sendable {
    public let activeTicker: MarketTicker
    public let orderBook: OrderBookSnapshot
    public let candles: [Candle]
    public let fundingPoints: [FundingPoint]
    public let positions: [Position]
    public let openOrders: [OpenOrder]
    public let tradeHistory: [TradeFill]
    public let fundingHistory: [FundingPayment]
    public let balances: [AssetBalance]
    public let account: AccountSummary
}

/// Single Source of Truth for positions, open orders, balances, and high-frequency ticks.
/// Guarantees thread-safe atomic mutations between WebSocket updates and user actions.
public actor TradingEngineActor {
    private var ticker: MarketTicker
    private var orderBook: OrderBookSnapshot
    private var candleBuffer = RingBuffer<Candle>(capacity: 120)
    private var tickBuffer = RingBuffer<Double>(capacity: 512)
    private var fundingPoints: [FundingPoint]
    private var positions: [Position]
    private var openOrders: [OpenOrder]
    private var tradeHistory: [TradeFill]
    private var fundingHistory: [FundingPayment]
    private var balances: [AssetBalance]
    private var availableUSDC: Double

    public init() {
        let seedTicker = MarketTicker(
            symbol: "INIT-USDC",
            baseAsset: "INIT",
            maxLeverage: 3,
            markPrice: 0.22843,
            change24h: 0.02198,
            change24hPercent: 10.65,
            priceDecimals: 5
        )
        self.ticker = seedTicker
        self.orderBook = Self.makeOrderBook(symbol: seedTicker.symbol, mid: 0.22854, tickSize: 0.01)
        self.fundingPoints = Self.seedFundingPoints()
        self.positions = Self.seedPositions()
        self.openOrders = Self.seedOpenOrders()
        self.tradeHistory = Self.seedTradeHistory()
        self.fundingHistory = Self.seedFundingHistory()
        self.balances = [
            AssetBalance(asset: "USDC", total: 11221.74, usdcValue: 11221.74),
            AssetBalance(asset: "HYPE", total: 0.02, usdcValue: 0.65),
            AssetBalance(asset: "MAX", total: 0.0, usdcValue: 0.0)
        ]
        self.availableUSDC = 1397.33

        for candle in Self.seedCandles(basePrice: 0.22843) {
            candleBuffer.append(candle)
        }
        tickBuffer.append(seedTicker.markPrice)
    }

    public func currentSnapshot() -> TradingSnapshot {
        TradingSnapshot(
            activeTicker: ticker,
            orderBook: orderBook,
            candles: candleBuffer.snapshot(),
            fundingPoints: fundingPoints,
            positions: positions,
            openOrders: openOrders,
            tradeHistory: tradeHistory,
            fundingHistory: fundingHistory,
            balances: balances,
            account: computeAccountSummary()
        )
    }

    public func applyMarketTick(markPrice: Double, tickSize: Double = 0.01) -> TradingSnapshot {
        guard markPrice.isFinite, markPrice > 0 else { return currentSnapshot() }

        let oldPrice = ticker.markPrice
        let delta = markPrice - oldPrice
        ticker.markPrice = markPrice
        ticker.change24h += delta
        let base = max(markPrice - ticker.change24h, 0.0001)
        ticker.change24hPercent = (ticker.change24h / base) * 100.0

        tickBuffer.append(markPrice)
        orderBook = Self.makeOrderBook(symbol: ticker.symbol, mid: markPrice, tickSize: tickSize)

        for i in positions.indices {
            if positions[i].symbol == ticker.symbol {
                positions[i].markPrice = markPrice
            }
        }

        // Update latest candle close cleanly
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

        if type == .market {
            let fillPrice = ticker.markPrice
            let fill = TradeFill(
                symbol: ticker.symbol,
                baseAsset: ticker.baseAsset,
                side: side,
                actionLabel: side == .long ? "Open Long" : "Open Short",
                price: fillPrice,
                size: size,
                feeUSDC: fillPrice * size * 0.00035,
                role: "Taker"
            )
            tradeHistory.insert(fill, at: 0)
            applyFillToPositions(fill: fill, leverage: ticker.maxLeverage)
        } else {
            let order = OpenOrder(
                symbol: ticker.symbol,
                baseAsset: ticker.baseAsset,
                side: side,
                type: type,
                price: price,
                size: size,
                reduceOnly: reduceOnly,
                tif: tif
            )
            openOrders.insert(order, at: 0)
        }

        return currentSnapshot()
    }

    public func cancelOrder(id: UUID) -> TradingSnapshot {
        openOrders.removeAll { $0.id == id }
        return currentSnapshot()
    }

    public func cancelAllOrders() -> TradingSnapshot {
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
                role: "Taker"
            ),
            at: 0
        )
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

    // MARK: - Seed Data matching /mnt/d/pic

    public static func makeOrderBook(symbol: String, mid: Double, tickSize: Double) -> OrderBookSnapshot {
        let step = max(tickSize * 0.5, 0.00001)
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

    private static func seedPositions() -> [Position] {
        [
            Position(
                symbol: "INIT-USDC",
                baseAsset: "INIT",
                side: .short,
                leverage: 3,
                size: 9433,
                entryPrice: 0.23322,
                markPrice: 0.22764,
                liquidationPrice: 0.76892,
                fundingPaidUSDC: -120.00
            ),
            Position(
                symbol: "BTC-USDC",
                baseAsset: "BTC",
                side: .long,
                leverage: 40,
                size: 3.12785,
                entryPrice: 93820.0,
                markPrice: 94281.8,
                liquidationPrice: 89110.0,
                fundingPaidUSDC: -18.42
            )
        ]
    }

    private static func seedOpenOrders() -> [OpenOrder] {
        [
            OpenOrder(
                symbol: "ETH-USDC",
                baseAsset: "ETH",
                side: .short,
                type: .limit,
                price: 1560.0,
                size: 6.6755
            ),
            OpenOrder(
                symbol: "BTC-USDC",
                baseAsset: "BTC",
                side: .long,
                type: .limit,
                price: 91200.0,
                size: 0.15
            ),
            OpenOrder(
                symbol: "ZEC-USDC",
                baseAsset: "ZEC",
                side: .short,
                type: .limit,
                price: 54.2,
                size: 120.0
            )
        ]
    }

    private static func seedTradeHistory() -> [TradeFill] {
        [
            TradeFill(symbol: "VVV-USDC", baseAsset: "VVV", side: .short, actionLabel: "Open Short", price: 11.42, size: 125.0, feeUSDC: 0.50, role: "Taker"),
            TradeFill(symbol: "FOGO-USDC", baseAsset: "FOGO", side: .short, actionLabel: "Open Short", price: 0.0842, size: 12500.0, feeUSDC: 0.37, role: "Maker"),
            TradeFill(symbol: "INIT-USDC", baseAsset: "INIT", side: .short, actionLabel: "Open Short", price: 0.23322, size: 9433.0, feeUSDC: 0.77, role: "Maker")
        ]
    }

    private static func seedFundingHistory() -> [FundingPayment] {
        [
            FundingPayment(baseAsset: "FOGO", side: .short, ratePercent: -0.0433, paymentUSDC: -0.9402, positionSize: 2171.36),
            FundingPayment(baseAsset: "ZEC", side: .short, ratePercent: 0.0125, paymentUSDC: 0.4210, positionSize: 3368.00),
            FundingPayment(baseAsset: "INIT", side: .short, ratePercent: -0.0184, paymentUSDC: -0.3951, positionSize: 2147.33)
        ]
    }

    private static func seedCandles(basePrice: Double) -> [Candle] {
        let now = Date()
        var price = basePrice * 0.90
        return (0..<40).map { i in
            let t = now.addingTimeInterval(Double(i - 40) * 3600)
            let drift = Double.random(in: -0.008...0.011)
            let open = price
            let close = max(0.05, open + drift)
            let high = max(open, close) + Double.random(in: 0.002...0.012)
            let low = max(0.04, min(open, close) - Double.random(in: 0.002...0.010))
            let vol = Double.random(in: 120_000...900_000)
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
