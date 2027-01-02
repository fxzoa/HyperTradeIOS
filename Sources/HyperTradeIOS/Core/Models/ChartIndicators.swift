import Foundation

enum ChartIndicators {
    struct Point {
        let index: Int
        let value: Double
    }

    struct BollingerPoint {
        let index: Int
        let upper: Double
        let middle: Double
        let lower: Double
    }

    static func movingAverage(candles: [Candle], period: Int, of value: (Candle) -> Double = \.close) -> [Point] {
        guard period > 0, candles.count >= period else { return [] }
        return ((period - 1)..<candles.count).map { i in
            let slice = candles[(i - period + 1)...i]
            let avg = slice.reduce(0.0) { $0 + value($1) } / Double(period)
            return Point(index: i, value: avg)
        }
    }

    static func bollingerBands(candles: [Candle], period: Int, multiplier: Double) -> [BollingerPoint] {
        guard period > 0, candles.count >= period else { return [] }
        return ((period - 1)..<candles.count).map { i in
            let closes = candles[(i - period + 1)...i].map(\.close)
            let mean = closes.reduce(0.0, +) / Double(period)
            let variance = closes.reduce(0.0) { $0 + pow($1 - mean, 2) } / Double(period)
            let std = sqrt(variance)
            return BollingerPoint(
                index: i,
                upper: mean + multiplier * std,
                middle: mean,
                lower: mean - multiplier * std
            )
        }
    }

    static func heikinAshi(candles: [Candle]) -> [Candle] {
        var result: [Candle] = []
        result.reserveCapacity(candles.count)
        for (i, c) in candles.enumerated() {
            let haClose = (c.open + c.high + c.low + c.close) / 4.0
            let haOpen = i == 0 ? (c.open + c.close) / 2.0 : (result[i - 1].open + result[i - 1].close) / 2.0
            let haHigh = max(c.high, max(haOpen, haClose))
            let haLow = min(c.low, min(haOpen, haClose))
            result.append(Candle(time: c.time, open: haOpen, high: haHigh, low: haLow, close: haClose, volume: c.volume))
        }
        return result
    }
}
