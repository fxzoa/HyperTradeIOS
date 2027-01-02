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
    var markets: [MarketTicker]
    var activeSymbol: String
    var activeTimeframe: String = "1H"
    var orderBook: OrderBookSnapshot
    var rawOrderBook: OrderBookSnapshot?
    var candleBuffer = RingBuffer<Candle>(capacity: ChartZoom.maximumCandles)
    var tickBuffer = RingBuffer<Double>(capacity: 512)
    var fundingPoints: [FundingPoint]
    var positions: [Position]
    var openOrders: [OpenOrder]
    var orderHistory: [OrderHistoryItem]
    var tradeHistory: [TradeFill]
    var fundingHistory: [FundingPayment]
    var balances: [AssetBalance]
    var availableUSDC: Double
    var liveWithdrawableUSDC: Double?
    var liveAccountBaselineUSDC: Double?
    var prevDayPrices: [String: Double] = [:]
    var favoriteSymbols: Set<String>
    var pendingSelectedSymbol: String?

    public init(
        markets: [MarketTicker] = [],
        activeSymbol: String? = nil,
        orderBook: OrderBookSnapshot? = nil,
        candles: [Candle] = [],
        fundingPoints: [FundingPoint] = [],
        positions: [Position] = [],
        openOrders: [OpenOrder] = [],
        orderHistory: [OrderHistoryItem] = [],
        tradeHistory: [TradeFill] = [],
        fundingHistory: [FundingPayment] = [],
        balances: [AssetBalance] = [],
        availableUSDC: Double = 0
    ) {
        self.markets = markets
        self.favoriteSymbols = Set(markets.filter(\.isFavorite).map(\.symbol))
        let resolvedActive = activeSymbol ?? markets.first?.symbol ?? MarketTicker.placeholder.symbol
        self.activeSymbol = resolvedActive
        let initialMid = markets.first(where: { $0.symbol == resolvedActive })?.markPrice ?? 0
        self.orderBook = orderBook ?? OrderBookSnapshot(symbol: resolvedActive, midPrice: initialMid, asks: [], bids: [])
        self.fundingPoints = fundingPoints
        self.positions = positions
        self.openOrders = openOrders
        self.orderHistory = orderHistory
        self.tradeHistory = tradeHistory
        self.fundingHistory = fundingHistory
        self.balances = balances
        self.availableUSDC = availableUSDC

        for candle in candles {
            candleBuffer.append(candle)
        }
        if initialMid > 0 {
            tickBuffer.append(initialMid)
        }
    }

    var activeTicker: MarketTicker {
        markets.first(where: { $0.symbol == activeSymbol }) ?? markets.first ?? MarketTicker.placeholder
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
                exchangeOid: incoming.exchangeOid,
                isTrigger: incoming.isTrigger,
                orderTypeLabel: incoming.orderTypeLabel
            )
        }

        let freeMargin = max(0, live.accountValueUSDC - live.totalMarginUsedUSDC)
        self.liveWithdrawableUSDC = max(0, live.withdrawableUSDC)
        self.availableUSDC = live.withdrawableUSDC > 0 ? live.withdrawableUSDC : freeMargin
        let currentUnrealized = self.positions.reduce(0.0) { $0 + $1.unrealizedPnL }
        self.liveAccountBaselineUSDC = live.accountValueUSDC - currentUnrealized
        if let idx = self.balances.firstIndex(where: { $0.asset == "USDC" }) {
            self.balances[idx].total = live.accountValueUSDC
            self.balances[idx].usdcValue = live.accountValueUSDC
        } else {
            self.balances.insert(AssetBalance(asset: "USDC", total: live.accountValueUSDC, usdcValue: live.accountValueUSDC), at: 0)
        }
        return currentSnapshot()
    }

    /// Drops everything that belongs to the previous account or network.
    public func resetAccountData() -> TradingSnapshot {
        positions = []
        openOrders = []
        orderHistory = []
        tradeHistory = []
        fundingHistory = []
        balances = []
        availableUSDC = 0
        liveWithdrawableUSDC = nil
        liveAccountBaselineUSDC = nil
        return currentSnapshot()
    }

    public func applyLiveTradeHistory(_ incoming: [TradeFill]) -> TradingSnapshot {
        let existingByTid = Dictionary(
            self.tradeHistory.compactMap { fill -> (Int64, UUID)? in
                guard let tid = fill.exchangeTid else { return nil }
                return (tid, fill.id)
            },
            uniquingKeysWith: { first, _ in first }
        )
        self.tradeHistory = incoming.map { fill in
            guard let tid = fill.exchangeTid, let stableId = existingByTid[tid] else {
                return fill
            }
            return TradeFill(
                id: stableId,
                symbol: fill.symbol,
                baseAsset: fill.baseAsset,
                side: fill.side,
                actionLabel: fill.actionLabel,
                price: fill.price,
                size: fill.size,
                feeUSDC: fill.feeUSDC,
                closedPnLUSDC: fill.closedPnLUSDC,
                role: fill.role,
                timestamp: fill.timestamp,
                txHash: fill.txHash,
                exchangeTid: fill.exchangeTid
            )
        }
        return currentSnapshot()
    }

    public func applyFundingPoints(_ points: [FundingPoint]) -> TradingSnapshot {
        self.fundingPoints = points
        return currentSnapshot()
    }

    public func applyLiveFundingHistory(_ incoming: [FundingPayment]) -> TradingSnapshot {
        let existingByKey = Dictionary(
            self.fundingHistory.map { ("\($0.baseAsset)-\(Int64($0.timestamp.timeIntervalSince1970 * 1000))", $0.id) },
            uniquingKeysWith: { first, _ in first }
        )
        self.fundingHistory = incoming.map { item in
            let key = "\(item.baseAsset)-\(Int64(item.timestamp.timeIntervalSince1970 * 1000))"
            guard let stableId = existingByKey[key] else { return item }
            return FundingPayment(
                id: stableId,
                baseAsset: item.baseAsset,
                side: item.side,
                ratePercent: item.ratePercent,
                paymentUSDC: item.paymentUSDC,
                positionSize: item.positionSize,
                timestamp: item.timestamp
            )
        }
        return currentSnapshot()
    }

    private func computeAccountSummary() -> AccountSummary {
        let totalUnrealized = positions.reduce(0.0) { $0 + $1.unrealizedPnL }
        let totalMaint = positions.reduce(0.0) { $0 + ($1.marginUSDC * 0.5) }
        let portfolio: Double
        if let liveBaseline = liveAccountBaselineUSDC {
            portfolio = max(0, liveBaseline + totalUnrealized)
        } else {
            let usdcBalance = balances.first(where: { $0.asset == "USDC" })?.usdcValue ?? 0
            portfolio = max(0, usdcBalance + totalUnrealized)
        }
        let ratio = portfolio > 0 ? min(100, (totalMaint / portfolio) * 100.0) : 0
        let totalNotional = positions.reduce(0.0) { $0 + $1.positionValueUSDC }
        let effLev = portfolio > 0 ? totalNotional / portfolio : 0

        return AccountSummary(
            unifiedAccountRatioPercent: ratio,
            portfolioValueUSDC: portfolio,
            unrealizedPnLUSDC: totalUnrealized,
            maintMarginUSDC: totalMaint,
            unifiedLeverage: effLev,
            availableUSDC: availableUSDC,
            withdrawableUSDC: liveWithdrawableUSDC ?? availableUSDC
        )
    }
}
