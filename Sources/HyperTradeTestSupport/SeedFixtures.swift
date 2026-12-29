import Foundation
import HyperTradeCore

/// Test-only deterministic market, order, position, balance, and candle fixtures.
/// Lives exclusively in `HyperTradeTestSupport` so production app builds contain no mock data.
public enum SeedFixtures {
    public static func makeEngine() -> TradingEngineActor {
        let seededMarkets = markets()
        let first = seededMarkets[0]
        return TradingEngineActor(
            markets: seededMarkets,
            activeSymbol: first.symbol,
            orderBook: makeOrderBook(symbol: first.symbol, mid: first.markPrice, tickSize: 0.001),
            candles: candles(basePrice: first.markPrice, timeframe: "1H"),
            fundingPoints: fundingPoints(),
            positions: positions(),
            openOrders: openOrders(),
            orderHistory: orderHistory(),
            tradeHistory: tradeHistory(),
            fundingHistory: fundingHistory(),
            balances: balances(),
            availableUSDC: 1397.33
        )
    }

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

    public static func markets() -> [MarketTicker] {
        [
            MarketTicker(symbol: "INIT-USDC", baseAsset: "INIT", category: "Layer 1", maxLeverage: 3, markPrice: 0.22843, oraclePrice: 0.22851, volume24hUSDC: 42_180_000, openInterestUSDC: 19_420_000, fundingRatePercent: 0.0013, change24h: 0.02198, change24hPercent: 10.65, priceDecimals: 5, isFavorite: true),
            MarketTicker(symbol: "BTC-USDC", baseAsset: "BTC", category: "Layer 1", maxLeverage: 40, markPrice: 94281.8, oraclePrice: 94290.1, volume24hUSDC: 2_951_924_081, openInterestUSDC: 2_540_276_766, fundingRatePercent: 0.0013, change24h: 1245.5, change24hPercent: 1.34, priceDecimals: 1, isFavorite: true),
            MarketTicker(symbol: "ETH-USDC", baseAsset: "ETH", category: "Layer 1", maxLeverage: 25, markPrice: 1562.4, oraclePrice: 1562.9, volume24hUSDC: 984_112_000, openInterestUSDC: 612_400_000, fundingRatePercent: 0.0009, change24h: -24.8, change24hPercent: -1.56, priceDecimals: 2, isFavorite: true),
            MarketTicker(symbol: "SOL-USDC", baseAsset: "SOL", category: "Layer 1", maxLeverage: 20, markPrice: 184.62, oraclePrice: 184.70, volume24hUSDC: 521_440_000, openInterestUSDC: 298_000_000, fundingRatePercent: 0.0021, change24h: 7.42, change24hPercent: 4.19, priceDecimals: 2, isFavorite: false),
            MarketTicker(symbol: "VVV-USDC", baseAsset: "VVV", category: "AI", maxLeverage: 5, markPrice: 11.42, oraclePrice: 11.44, volume24hUSDC: 38_900_000, openInterestUSDC: 14_200_000, fundingRatePercent: -0.0042, change24h: -0.62, change24hPercent: -5.15, priceDecimals: 3, isFavorite: false),
            MarketTicker(symbol: "ZEC-USDC", baseAsset: "ZEC", category: "DeFi", maxLeverage: 10, markPrice: 54.18, oraclePrice: 54.21, volume24hUSDC: 26_150_000, openInterestUSDC: 11_800_000, fundingRatePercent: 0.0011, change24h: 1.93, change24hPercent: 3.69, priceDecimals: 2, isFavorite: false)
        ]
    }

    public static func positions() -> [Position] {
        [
            Position(symbol: "INIT-USDC", baseAsset: "INIT", side: .short, leverage: 3, size: 9433, entryPrice: 0.23322, markPrice: 0.22764, liquidationPrice: 0.76892, fundingPaidUSDC: -120.00),
            Position(symbol: "BTC-USDC", baseAsset: "BTC", side: .long, leverage: 40, size: 3.12785, entryPrice: 93820.0, markPrice: 94281.8, liquidationPrice: 89110.0, fundingPaidUSDC: -18.42)
        ]
    }

    public static func openOrders() -> [OpenOrder] {
        [
            OpenOrder(symbol: "ETH-USDC", baseAsset: "ETH", side: .short, type: .limit, price: 1560.0, size: 6.6755),
            OpenOrder(symbol: "BTC-USDC", baseAsset: "BTC", side: .long, type: .limit, price: 91200.0, size: 0.15),
            OpenOrder(symbol: "ZEC-USDC", baseAsset: "ZEC", side: .short, type: .limit, price: 54.2, size: 120.0)
        ]
    }

    public static func orderHistory() -> [OrderHistoryItem] {
        [
            OrderHistoryItem(baseAsset: "ENA", side: .long, type: .limit, price: 0.12397, filledSize: 16195, status: "Filled"),
            OrderHistoryItem(baseAsset: "BTC", side: .long, type: .limit, price: 93820.0, filledSize: 3.12785, status: "Filled"),
            OrderHistoryItem(baseAsset: "INIT", side: .short, type: .limit, price: 0.23322, filledSize: 9433, status: "Filled")
        ]
    }

    public static func tradeHistory() -> [TradeFill] {
        [
            TradeFill(symbol: "ENA-USDC", baseAsset: "ENA", side: .long, actionLabel: "Close Long", price: 0.12579, size: 16195, feeUSDC: 0.92, closedPnLUSDC: 11.91, role: "Maker"),
            TradeFill(symbol: "VVV-USDC", baseAsset: "VVV", side: .short, actionLabel: "Open Short", price: 11.42, size: 125.0, feeUSDC: 0.50, role: "Taker"),
            TradeFill(symbol: "INIT-USDC", baseAsset: "INIT", side: .short, actionLabel: "Open Short", price: 0.23322, size: 9433.0, feeUSDC: 0.77, role: "Maker")
        ]
    }

    public static func fundingHistory() -> [FundingPayment] {
        [
            FundingPayment(baseAsset: "FOGO", side: .short, ratePercent: -0.0087, paymentUSDC: -0.1951, positionSize: 1614139),
            FundingPayment(baseAsset: "ZEC", side: .short, ratePercent: 0.0125, paymentUSDC: 0.4210, positionSize: 3.87),
            FundingPayment(baseAsset: "INIT", side: .short, ratePercent: -0.0184, paymentUSDC: -0.3951, positionSize: 9433)
        ]
    }

    public static func balances() -> [AssetBalance] {
        [
            AssetBalance(asset: "USDC", total: 11221.74, usdcValue: 11221.74),
            AssetBalance(asset: "HYPE", total: 0.02, usdcValue: 0.65),
            AssetBalance(asset: "MAX", total: 0.0, usdcValue: 0.0)
        ]
    }

    public static func candles(basePrice: Double, timeframe: String) -> [Candle] {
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

    public static func fundingPoints() -> [FundingPoint] {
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
