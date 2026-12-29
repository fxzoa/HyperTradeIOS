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

    static func movingAverage(candles: [Candle], period: Int) -> [Point] {
        guard period > 0, candles.count >= period else { return [] }
        return ((period - 1)..<candles.count).map { i in
            let slice = candles[(i - period + 1)...i]
            let avg = slice.reduce(0.0) { $0 + $1.close } / Double(period)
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
}
