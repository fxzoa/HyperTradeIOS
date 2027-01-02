import Foundation

public struct Position: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let symbol: String
    public let baseAsset: String
    public let side: TradeSide
    public let leverage: Int
    public let marginMode: MarginMode
    public var size: Double
    public var entryPrice: Double
    public var markPrice: Double
    public var liquidationPrice: Double
    public var fundingPaidUSDC: Double
    public var takeProfit: Double?
    public var stopLoss: Double?

    public init(
        id: UUID = UUID(),
        symbol: String,
        baseAsset: String,
        side: TradeSide,
        leverage: Int,
        marginMode: MarginMode = .cross,
        size: Double,
        entryPrice: Double,
        markPrice: Double,
        liquidationPrice: Double,
        fundingPaidUSDC: Double,
        takeProfit: Double? = nil,
        stopLoss: Double? = nil
    ) {
        self.id = id
        self.symbol = symbol
        self.baseAsset = baseAsset
        self.side = side
        self.leverage = leverage
        self.marginMode = marginMode
        self.size = size
        self.entryPrice = entryPrice
        self.markPrice = markPrice
        self.liquidationPrice = liquidationPrice
        self.fundingPaidUSDC = fundingPaidUSDC
        self.takeProfit = takeProfit
        self.stopLoss = stopLoss
    }

    public var positionValueUSDC: Double { abs(size) * markPrice }
    public var marginUSDC: Double { leverage > 0 ? positionValueUSDC / Double(leverage) : 0 }
    public var unrealizedPnL: Double {
        let diff = side == .long ? (markPrice - entryPrice) : (entryPrice - markPrice)
        return diff * abs(size)
    }
    public var roePercent: Double {
        (unrealizedPnL / max(marginUSDC, 0.0001)) * 100.0
    }
}

public struct OpenOrder: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let symbol: String
    public let baseAsset: String
    public let side: TradeSide
    public let type: OrderType
    public var price: Double
    public var size: Double
    public let reduceOnly: Bool
    public let tif: TimeInForce
    public let triggerPrice: Double?
    public let createdAt: Date
    public let exchangeOid: Int64?
    /// Stop / take-profit order resting off the book until `triggerPrice` is reached.
    public let isTrigger: Bool
    /// Order type as the exchange names it, e.g. "Stop Market".
    public let orderTypeLabel: String?

    public init(
        id: UUID = UUID(),
        symbol: String,
        baseAsset: String,
        side: TradeSide,
        type: OrderType,
        price: Double,
        size: Double,
        reduceOnly: Bool = false,
        tif: TimeInForce = .gtc,
        triggerPrice: Double? = nil,
        createdAt: Date = .now,
        exchangeOid: Int64? = nil,
        isTrigger: Bool = false,
        orderTypeLabel: String? = nil
    ) {
        self.id = id
        self.symbol = symbol
        self.baseAsset = baseAsset
        self.side = side
        self.type = type
        self.price = price
        self.size = size
        self.reduceOnly = reduceOnly
        self.tif = tif
        self.triggerPrice = triggerPrice
        self.createdAt = createdAt
        self.exchangeOid = exchangeOid
        self.isTrigger = isTrigger
        self.orderTypeLabel = orderTypeLabel
    }
}

public struct OrderHistoryItem: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let baseAsset: String
    public let side: TradeSide
    public let type: OrderType
    public let price: Double
    public let filledSize: Double
    public let triggerPrice: Double?
    public let status: String
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        baseAsset: String,
        side: TradeSide,
        type: OrderType,
        price: Double,
        filledSize: Double,
        triggerPrice: Double? = nil,
        status: String,
        timestamp: Date = .now
    ) {
        self.id = id
        self.baseAsset = baseAsset
        self.side = side
        self.type = type
        self.price = price
        self.filledSize = filledSize
        self.triggerPrice = triggerPrice
        self.status = status
        self.timestamp = timestamp
    }
}

public struct TradeFill: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let symbol: String
    public let baseAsset: String
    public let side: TradeSide
    public let actionLabel: String
    public let price: Double
    public let size: Double
    public let feeUSDC: Double
    public let closedPnLUSDC: Double?
    public let role: String
    public let timestamp: Date
    public let txHash: String?
    public let exchangeTid: Int64?

    public init(
        id: UUID = UUID(),
        symbol: String,
        baseAsset: String,
        side: TradeSide,
        actionLabel: String,
        price: Double,
        size: Double,
        feeUSDC: Double,
        closedPnLUSDC: Double? = nil,
        role: String,
        timestamp: Date = .now,
        txHash: String? = nil,
        exchangeTid: Int64? = nil
    ) {
        self.id = id
        self.symbol = symbol
        self.baseAsset = baseAsset
        self.side = side
        self.actionLabel = actionLabel
        self.price = price
        self.size = size
        self.feeUSDC = feeUSDC
        self.closedPnLUSDC = closedPnLUSDC
        self.role = role
        self.timestamp = timestamp
        self.txHash = txHash
        self.exchangeTid = exchangeTid
    }
}

public struct FundingPayment: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let baseAsset: String
    public let side: TradeSide
    public let ratePercent: Double
    public let paymentUSDC: Double
    public let positionSize: Double
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        baseAsset: String,
        side: TradeSide,
        ratePercent: Double,
        paymentUSDC: Double,
        positionSize: Double,
        timestamp: Date = .now
    ) {
        self.id = id
        self.baseAsset = baseAsset
        self.side = side
        self.ratePercent = ratePercent
        self.paymentUSDC = paymentUSDC
        self.positionSize = positionSize
        self.timestamp = timestamp
    }
}

public struct AssetBalance: Identifiable, Codable, Sendable, Equatable {
    public var id: String { asset }
    public let asset: String
    public var total: Double
    public var usdcValue: Double

    public init(asset: String, total: Double, usdcValue: Double) {
        self.asset = asset
        self.total = total
        self.usdcValue = usdcValue
    }
}

public struct AccountSummary: Sendable, Equatable {
    public var unifiedAccountRatioPercent: Double
    public var portfolioValueUSDC: Double
    public var unrealizedPnLUSDC: Double
    public var maintMarginUSDC: Double
    public var unifiedLeverage: Double
    public var availableUSDC: Double
    public var withdrawableUSDC: Double

    public init(
        unifiedAccountRatioPercent: Double,
        portfolioValueUSDC: Double,
        unrealizedPnLUSDC: Double,
        maintMarginUSDC: Double,
        unifiedLeverage: Double,
        availableUSDC: Double,
        withdrawableUSDC: Double? = nil
    ) {
        self.unifiedAccountRatioPercent = unifiedAccountRatioPercent
        self.portfolioValueUSDC = portfolioValueUSDC
        self.unrealizedPnLUSDC = unrealizedPnLUSDC
        self.maintMarginUSDC = maintMarginUSDC
        self.unifiedLeverage = unifiedLeverage
        self.availableUSDC = availableUSDC
        self.withdrawableUSDC = withdrawableUSDC ?? availableUSDC
    }
}
