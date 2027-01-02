import Foundation

/// What the candlestick chart draws, derived from the full candle history: the visible candles,
/// their price range and the indicator lines over them. Indicators are computed over the whole
/// history so that they reach the left edge when zoomed in, and their positions count from the
/// first visible candle.
public struct ChartSeries: Sendable {
    public struct Point: Sendable, Equatable {
        public let position: Int
        public let value: Double
    }

    public struct Band: Sendable, Equatable {
        public let position: Int
        public let upper: Double
        public let middle: Double
        public let lower: Double
    }

    private static let movingAveragePeriod = 7
    private static let bollingerPeriod = 20
    private static let bollingerMultiplier = 2.0
    private static let volumeAveragePeriod = 5

    /// The latest candles, oldest first, in the chosen style.
    public let candles: [Candle]
    public let minLow: Double
    public let maxHigh: Double
    /// Height of the price scale; never zero.
    public let priceSpan: Double
    public let volumeAverage: [Point]
    /// Top of the volume scale. The average reaches back past the first visible bar, so it can
    /// exceed every visible volume.
    public let volumeMaximum: Double

    private let history: [Candle]
    private let firstVisible: Int

    public init(candles: [Candle], style: ChartStyleType, visibleCount: Int) {
        let history = style == .heikinAshi ? ChartIndicators.heikinAshi(candles: candles) : candles
        let visible = Array(history.suffix(visibleCount))
        let firstVisible = history.count - visible.count
        let volumeAverage = Self.visiblePoints(
            ChartIndicators.movingAverage(candles: history, period: Self.volumeAveragePeriod, of: \.volume),
            from: firstVisible
        )
        let minLow = visible.map(\.low).min() ?? 0
        let maxHigh = visible.map(\.high).max() ?? 1

        self.history = history
        self.firstVisible = firstVisible
        self.candles = visible
        self.minLow = minLow
        self.maxHigh = maxHigh
        self.priceSpan = max(maxHigh - minLow, 0.0001)
        self.volumeAverage = volumeAverage
        self.volumeMaximum = max(visible.map(\.volume).max() ?? 1, volumeAverage.map(\.value).max() ?? 1, 1)
    }

    /// Computed on demand: the line can be switched off.
    public var movingAverage: [Point] {
        Self.visiblePoints(
            ChartIndicators.movingAverage(candles: history, period: Self.movingAveragePeriod),
            from: firstVisible
        )
    }

    /// Computed on demand: the bands can be switched off.
    public var bollingerBands: [Band] {
        ChartIndicators.bollingerBands(candles: history, period: Self.bollingerPeriod, multiplier: Self.bollingerMultiplier)
            .filter { $0.index >= firstVisible }
            .map { Band(position: $0.index - firstVisible, upper: $0.upper, middle: $0.middle, lower: $0.lower) }
    }

    private static func visiblePoints(_ points: [ChartIndicators.Point], from firstVisible: Int) -> [Point] {
        points
            .filter { $0.index >= firstVisible }
            .map { Point(position: $0.index - firstVisible, value: $0.value) }
    }
}
