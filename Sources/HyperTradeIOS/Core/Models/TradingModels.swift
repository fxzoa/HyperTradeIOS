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

public enum ChartTimeframe: String, CaseIterable, Identifiable, Codable, Sendable {
    case m5 = "5m"
    case m15 = "15m"
    case h1 = "1H"
    case h4 = "4H"
    case d1 = "1D"
    case w1 = "1W"
    case mo1 = "1M"

    public var id: String { rawValue }

    public var apiInterval: String {
        switch self {
        case .m5: return "5m"
        case .m15: return "15m"
        case .h1: return "1h"
        case .h4: return "4h"
        case .d1: return "1d"
        case .w1: return "1w"
        case .mo1: return "1M"
        }
    }

    public var milliseconds: Int64 {
        switch self {
        case .m5: return 5 * 60_000
        case .m15: return 15 * 60_000
        case .h1: return 60 * 60_000
        case .h4: return 4 * 60 * 60_000
        case .d1: return 24 * 60 * 60_000
        case .w1: return 7 * 24 * 60 * 60_000
        case .mo1: return 30 * 24 * 60 * 60_000
        }
    }

    public var includesTimeInLabel: Bool {
        switch self {
        case .d1, .w1, .mo1: return false
        case .m5, .m15, .h1, .h4: return true
        }
    }

    public static func from(apiOrLabel value: String) -> ChartTimeframe? {
        if value == "1M" { return .mo1 }
        if value == "1m" { return nil }
        return allCases.first { $0.apiInterval == value.lowercased() }
    }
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
    public var cancelConfirm: Bool = true

    public init() {}

    /// Preferences saved before a setting existed must still load: synthesized decoding would
    /// fail on the missing key and reset every stored preference.
    public init(from decoder: Decoder) throws {
        self.init()
        let stored = try decoder.container(keyedBy: CodingKeys.self)
        func read(_ key: CodingKeys, _ fallback: Bool) throws -> Bool {
            try stored.decodeIfPresent(Bool.self, forKey: key) ?? fallback
        }
        keepAlive = try read(.keepAlive, keepAlive)
        orderConfirm = try read(.orderConfirm, orderConfirm)
        closeConfirm = try read(.closeConfirm, closeConfirm)
        reverseConfirm = try read(.reverseConfirm, reverseConfirm)
        clickBookSetSize = try read(.clickBookSetSize, clickBookSetSize)
        animateBook = try read(.animateBook, animateBook)
        showChartTrades = try read(.showChartTrades, showChartTrades)
        showPnl = try read(.showPnl, showPnl)
        bgFillNotify = try read(.bgFillNotify, bgFillNotify)
        playSoundOnFill = try read(.playSoundOnFill, playSoundOnFill)
        cancelConfirm = try read(.cancelConfirm, cancelConfirm)
    }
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

    public static let placeholder = MarketTicker(
        symbol: "BTC-USDC",
        baseAsset: "BTC",
        category: "Perp",
        maxLeverage: 1,
        markPrice: 0,
        oraclePrice: 0,
        volume24hUSDC: 0,
        openInterestUSDC: 0,
        fundingRatePercent: 0,
        change24h: 0,
        change24hPercent: 0,
        priceDecimals: 2,
        isFavorite: false
    )

    public static func fallbackTickSize(forPriceDecimals decimals: Int) -> Double {
        max(0.00001, pow(10.0, -Double(min(decimals, 5))))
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

    public func grouped(by tickSize: Double, maxLevels: Int = 5) -> OrderBookSnapshot {
        guard tickSize.isFinite, tickSize > 0, maxLevels > 0 else { return self }
        guard !asks.isEmpty || !bids.isEmpty || (midPrice.isFinite && midPrice > 0) else { return self }

        func aggregate(_ levels: [OrderBookLevel], roundUp: Bool) -> [(bucket: Int64, price: Double, size: Double)] {
            var buckets: [Int64: Double] = [:]
            for level in levels where level.price.isFinite && level.price > 0 && level.sizeUSDC.isFinite && level.sizeUSDC > 0 {
                let ratio = level.price / tickSize
                let rawIndex = roundUp ? ceil(ratio - 1e-9) : floor(ratio + 1e-9)
                guard rawIndex.isFinite, abs(rawIndex) < Double(Int64.max / 2) else { continue }
                let key = Int64(rawIndex)
                buckets[key, default: 0] += level.sizeUSDC
            }

            let anchor: Int64?
            if roundUp {
                anchor = buckets.keys.min() ?? ((midPrice.isFinite && midPrice > 0) ? Int64(ceil((midPrice / tickSize) - 1e-9)) : nil)
            } else {
                anchor = buckets.keys.max() ?? ((midPrice.isFinite && midPrice > 0) ? Int64(floor((midPrice / tickSize) + 1e-9)) : nil)
            }
            guard let startBucket = anchor else { return [] }

            var ladder: [(bucket: Int64, price: Double, size: Double)] = []
            ladder.reserveCapacity(maxLevels)
            for step in 0..<maxLevels {
                let key = roundUp ? (startBucket + Int64(step)) : (startBucket - Int64(step))
                guard key > 0 else { break }
                ladder.append((bucket: key, price: Double(key) * tickSize, size: buckets[key] ?? 0))
            }
            return ladder
        }

        let groupedAsks = aggregate(asks, roundUp: true)
        let groupedBids = aggregate(bids, roundUp: false)
        let maxNotional = max(
            groupedAsks.map(\.size).max() ?? 1,
            groupedBids.map(\.size).max() ?? 1,
            1
        )
        let askLevels = groupedAsks.reversed().map {
            OrderBookLevel(side: .short, price: $0.price, sizeUSDC: $0.size, depthRatio: $0.size > 0 ? $0.size / maxNotional : 0)
        }
        let bidLevels = groupedBids.map {
            OrderBookLevel(side: .long, price: $0.price, sizeUSDC: $0.size, depthRatio: $0.size > 0 ? $0.size / maxNotional : 0)
        }
        return OrderBookSnapshot(symbol: symbol, midPrice: midPrice, asks: askLevels, bids: bidLevels, timestamp: timestamp)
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
