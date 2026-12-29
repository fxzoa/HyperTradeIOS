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

public enum ChartStyleType: String, CaseIterable, Identifiable, Codable, Sendable {
    case candles
    case heikinAshi

    public var id: String { rawValue }
}

public struct SettingsState: Codable, Sendable, Equatable {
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
    public var maxLeverage: Int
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
