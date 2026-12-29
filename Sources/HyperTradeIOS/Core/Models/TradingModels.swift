import Foundation

public enum TradeSide: String, Codable, Sendable, CaseIterable {
    case long
    case short

    public var isLong: Bool { self == .long }
}

public enum OrderType: String, Codable, Sendable, CaseIterable {
    case limit
    case market
}

public enum MarginMode: String, Codable, Sendable, CaseIterable {
    case cross
    case isolated
}

public enum TimeInForce: String, Codable, Sendable, CaseIterable {
    case gtc = "GTC"
    case ioc = "IOC"
    case alo = "ALO"
}

public enum OrderBookDisplayMode: String, CaseIterable, Sendable {
    case split
    case asksOnly
    case bidsOnly
}

public enum ChartStyleType: String, CaseIterable, Identifiable, Sendable {
    case candles
    case heikinAshi

    public var id: String { rawValue }
}

public enum TwoFAMethod: String, CaseIterable, Identifiable, Sendable {
    case email
    case googleAuthenticator

    public var id: String { rawValue }
}

public struct AuthSession: Sendable, Equatable {
    public let email: String
    public let method: TwoFAMethod
    public let isLiveConnected: Bool
    public let walletAddress: String?

    public init(email: String, method: TwoFAMethod, isLiveConnected: Bool = false, walletAddress: String? = nil) {
        self.email = email
        self.method = method
        self.isLiveConnected = isLiveConnected
        self.walletAddress = walletAddress
    }

    public var shortLabel: String {
        if let addr = walletAddress, addr.count > 12 {
            return "\(addr.prefix(6))...\(addr.suffix(4))"
        }
        let prefix = email.split(separator: "@").first.map(String.init) ?? email
        return prefix.count > 8 ? "\(prefix.prefix(8))..." : "\(prefix)@..."
    }
}

public struct SettingsState: Sendable, Equatable {
    public var keepAlive: Bool = true
    public var orderConfirm: Bool = true
    public var closeConfirm: Bool = true
    public var reverseConfirm: Bool = true
    public var clickBookSetSize: Bool = true
    public var animateBook: Bool = false
    public var showChartTrades: Bool = false
    public var showPnl: Bool = true
    public var bgFillNotify: Bool = true
    public var playSoundOnFill: Bool = true

    public init() {}
}

public struct MarketTicker: Identifiable, Codable, Sendable, Equatable {
    public var id: String { symbol }
    public let symbol: String        // e.g. "INIT-USDC"
    public let baseAsset: String     // e.g. "INIT"
    public let category: String      // e.g. "AI", "Layer 1", "DeFi"
    public let maxLeverage: Int
    public var markPrice: Double
    public var oraclePrice: Double
    public var volume24hUSDC: Double
    public var openInterestUSDC: Double
    public var fundingRatePercent: Double
    public var change24h: Double
    public var change24hPercent: Double
    public var priceDecimals: Int
    public var isFavorite: Bool

    public init(
        symbol: String,
        baseAsset: String,
        category: String = "Layer 1",
        maxLeverage: Int,
        markPrice: Double,
        oraclePrice: Double? = nil,
        volume24hUSDC: Double = 12_500_000,
        openInterestUSDC: Double = 8_400_000,
        fundingRatePercent: Double = 0.0013,
        change24h: Double,
        change24hPercent: Double,
        priceDecimals: Int,
        isFavorite: Bool = false
    ) {
        self.symbol = symbol
        self.baseAsset = baseAsset
        self.category = category
        self.maxLeverage = maxLeverage
        self.markPrice = markPrice
        self.oraclePrice = oraclePrice ?? markPrice
        self.volume24hUSDC = volume24hUSDC
        self.openInterestUSDC = openInterestUSDC
        self.fundingRatePercent = fundingRatePercent
        self.change24h = change24h
        self.change24hPercent = change24hPercent
        self.priceDecimals = priceDecimals
        self.isFavorite = isFavorite
    }
}

public struct OrderBookLevel: Identifiable, Codable, Sendable, Equatable {
    public var id: String { "\(side.rawValue)-\(price)" }
    public let side: TradeSide
    public let price: Double
    public let sizeUSDC: Double
    public let depthRatio: Double // 0...1 normalized for bar rendering

    public init(side: TradeSide, price: Double, sizeUSDC: Double, depthRatio: Double) {
        self.side = side
        self.price = price
        self.sizeUSDC = sizeUSDC
        self.depthRatio = depthRatio
    }
}

public struct OrderBookSnapshot: Sendable, Equatable {
    public let symbol: String
    public let midPrice: Double
    public let asks: [OrderBookLevel]
    public let bids: [OrderBookLevel]
    public let timestamp: Date

    public init(symbol: String, midPrice: Double, asks: [OrderBookLevel], bids: [OrderBookLevel], timestamp: Date = .now) {
        self.symbol = symbol
        self.midPrice = midPrice
        self.asks = asks
        self.bids = bids
        self.timestamp = timestamp
    }
}

public struct Candle: Identifiable, Codable, Sendable, Equatable {
    public var id: Date { time }
    public let time: Date
    public let open: Double
    public let high: Double
    public let low: Double
    public let close: Double
    public let volume: Double

    public init(time: Date, open: Double, high: Double, low: Double, close: Double, volume: Double) {
        self.time = time
        self.open = open
        self.high = high
        self.low = low
        self.close = close
        self.volume = volume
    }
}

public struct FundingPoint: Identifiable, Codable, Sendable, Equatable {
    public var id: Date { time }
    public let time: Date
    public let ratePercent: Double
    public let cumulativePercent: Double

    public init(time: Date, ratePercent: Double, cumulativePercent: Double) {
        self.time = time
        self.ratePercent = ratePercent
        self.cumulativePercent = cumulativePercent
    }
}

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
        exchangeOid: Int64? = nil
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
        timestamp: Date = .now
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

    public init(
        unifiedAccountRatioPercent: Double,
        portfolioValueUSDC: Double,
        unrealizedPnLUSDC: Double,
        maintMarginUSDC: Double,
        unifiedLeverage: Double,
        availableUSDC: Double
    ) {
        self.unifiedAccountRatioPercent = unifiedAccountRatioPercent
        self.portfolioValueUSDC = portfolioValueUSDC
        self.unrealizedPnLUSDC = unrealizedPnLUSDC
        self.maintMarginUSDC = maintMarginUSDC
        self.unifiedLeverage = unifiedLeverage
        self.availableUSDC = availableUSDC
    }
}
