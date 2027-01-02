import Foundation

/// `l2Book` returns 20 levels per side. Unless the exchange aggregates them, they span far less
/// than five display rows once the tick is coarser than the exchange's own price step.
public enum OrderBookAggregation {
    /// The `nSigFigs` whose price step equals `tick` (a power of ten) at this price,
    /// or `nil` for the full-precision book.
    public static func significantFigures(tick: Double, price: Double) -> Int? {
        guard tick.isFinite, tick > 0, price.isFinite, price > 0 else { return nil }
        let priceExponent = Int(floor(log10(price)))
        let tickExponent = Int(floor(log10(tick) + 1e-9))
        let figures = priceExponent + 1 - tickExponent
        // Five figures is the full precision; the API accepts no fewer than two.
        guard figures < 5 else { return nil }
        return max(2, figures)
    }
}
