import XCTest
@testable import HyperTradeCore

final class ChartSeriesTests: XCTestCase {
    /// Candle `n` (1-based) closes at `n` and trades `n * 100`.
    private func history(_ count: Int) -> [Candle] {
        (0..<count).map { i in
            let n = Double(i + 1)
            return Candle(
                time: Date(timeIntervalSince1970: Double(i) * 3600),
                open: n, high: n + 0.5, low: n - 0.5, close: n, volume: n * 100
            )
        }
    }

    private func series(_ count: Int, visible: Int, style: ChartStyleType = .candles) -> ChartSeries {
        ChartSeries(candles: history(count), style: style, visibleCount: visible)
    }

    func testShowsTheLatestCandlesAndScalesToThemOnly() {
        let chart = series(100, visible: 20)
        XCTAssertEqual(chart.candles.count, 20)
        XCTAssertEqual(chart.candles.first?.close, 81)
        XCTAssertEqual(chart.minLow, 80.5)
        XCTAssertEqual(chart.maxHigh, 100.5)
        XCTAssertEqual(chart.priceSpan, 20)
    }

    func testIndicatorLinesReachTheLeftEdgeWhenZoomedIn() {
        let chart = series(100, visible: 20)
        XCTAssertEqual(chart.movingAverage.map(\.position), Array(0..<20))
        XCTAssertEqual(chart.bollingerBands.map(\.position), Array(0..<20))
        XCTAssertEqual(chart.volumeAverage.map(\.position), Array(0..<20))
        // The first visible values are made of candles left of the edge: 75...81 and 77...81.
        XCTAssertEqual(chart.movingAverage.first?.value, 78)
        XCTAssertEqual(chart.volumeAverage.first?.value, 7900)
        XCTAssertEqual(chart.bollingerBands.first?.middle, 71.5)
    }

    func testIndicatorLinesStartOnceThereIsEnoughHistory() {
        let chart = series(8, visible: 60)
        XCTAssertEqual(chart.candles.count, 8)
        XCTAssertEqual(chart.volumeAverage.map(\.position), [4, 5, 6, 7])
        XCTAssertEqual(chart.volumeAverage.map(\.value), [300, 400, 500, 600])
        XCTAssertEqual(chart.movingAverage.map(\.position), [6, 7])
        XCTAssertEqual(chart.movingAverage.map(\.value), [4, 5])
        XCTAssertTrue(chart.bollingerBands.isEmpty)
    }

    func testBollingerBandsAreTwoStandardDeviationsAroundTheMean() throws {
        let band = try XCTUnwrap(series(20, visible: 20).bollingerBands.first)
        // Closes 1...20: mean 10.5, population variance (20² - 1) / 12 = 33.25.
        XCTAssertEqual(band.position, 19)
        XCTAssertEqual(band.middle, 10.5, accuracy: 1e-12)
        XCTAssertEqual(band.upper, 10.5 + 2 * 33.25.squareRoot(), accuracy: 1e-12)
        XCTAssertEqual(band.lower, 10.5 - 2 * 33.25.squareRoot(), accuracy: 1e-12)
    }

    func testVolumeScaleIncludesAnAverageAboveEveryVisibleBar() {
        var candles = history(10)
        candles[4] = Candle(time: candles[4].time, open: 5, high: 5.5, low: 4.5, close: 5, volume: 1_000_000)
        let chart = ChartSeries(candles: candles, style: .candles, visibleCount: 3)
        XCTAssertEqual(chart.candles.map(\.volume), [800, 900, 1000])
        // Largest average: the second visible bar, (1,000,000 + 600 + 700 + 800 + 900) / 5.
        XCTAssertEqual(chart.volumeMaximum, 200_600)
    }

    func testHeikinAshiIsBuiltFromTheWholeHistory() {
        let chart = series(100, visible: 20, style: .heikinAshi)
        let whole = series(100, visible: 100, style: .heikinAshi)
        XCTAssertEqual(chart.candles, Array(whole.candles.suffix(20)))
        XCTAssertNotEqual(chart.candles.first?.open, history(100)[80].open)
    }

    func testEmptyAndFlatHistoriesStillHaveAUsableScale() {
        let empty = series(0, visible: 60)
        XCTAssertTrue(empty.candles.isEmpty)
        XCTAssertEqual(empty.minLow, 0)
        XCTAssertEqual(empty.maxHigh, 1)
        XCTAssertEqual(empty.volumeMaximum, 1)
        XCTAssertTrue(empty.volumeAverage.isEmpty)

        let flat = Candle(time: Date(timeIntervalSince1970: 0), open: 7, high: 7, low: 7, close: 7, volume: 0)
        let chart = ChartSeries(candles: [flat], style: .candles, visibleCount: 60)
        XCTAssertEqual(chart.priceSpan, 0.0001)
        XCTAssertEqual(chart.volumeMaximum, 1)
    }
}
