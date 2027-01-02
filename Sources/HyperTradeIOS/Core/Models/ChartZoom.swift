import Foundation

/// How many candles the chart shows. Zooming in means fewer, wider candles.
public enum ChartZoom {
    public static let minimumCandles = 20
    /// Also the number of candles requested and retained, so that zooming out has data to show.
    public static let maximumCandles = 500
    public static let defaultCandles = 60

    private static let buttonSteps = [20, 30, 45, 60, 90, 130, 200, 300, 500]

    public static func clamp(_ count: Int) -> Int {
        min(maximumCandles, max(minimumCandles, count))
    }

    /// Pinch: spreading the fingers (`magnification` above 1) shows fewer candles.
    public static func count(from base: Int, magnification: Double) -> Int {
        guard magnification.isFinite, magnification > 0 else { return clamp(base) }
        let scaled = (Double(clamp(base)) / magnification).rounded()
        return Int(min(Double(maximumCandles), max(Double(minimumCandles), scaled)))
    }

    public static func zoomedIn(from count: Int) -> Int {
        buttonSteps.last { $0 < count } ?? minimumCandles
    }

    public static func zoomedOut(from count: Int) -> Int {
        buttonSteps.first { $0 > count } ?? maximumCandles
    }
}
