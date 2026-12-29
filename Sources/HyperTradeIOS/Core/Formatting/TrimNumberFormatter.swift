import Foundation

/// Number formatting helpers that strip trailing zeros after the decimal point.
/// If all fractional digits are zero, only the integer part is rendered.
public enum TrimNumberFormatter {
    public static func format(_ value: Double, maxDecimals: Int = 5) -> String {
        guard value.isFinite else { return "0" }
        let clamped = max(0, min(maxDecimals, 10))
        var raw = String(format: "%.\(clamped)f", value)
        if raw.contains(".") {
            while raw.hasSuffix("0") {
                raw.removeLast()
            }
            if raw.hasSuffix(".") {
                raw.removeLast()
            }
        }
        if raw == "-0" || raw.isEmpty {
            return "0"
        }
        return raw
    }

    public static func formatPrice(_ value: Double, decimals: Int = 5) -> String {
        format(value, maxDecimals: decimals)
    }

    public static func formatSize(_ value: Double, maxDecimals: Int = 5) -> String {
        format(value, maxDecimals: maxDecimals)
    }

    public static func formatUSDC(_ value: Double, maxDecimals: Int = 2, withSymbol: Bool = true) -> String {
        let num = format(abs(value), maxDecimals: maxDecimals)
        let sign = value < 0 && num != "0" ? "-" : ""
        return withSymbol ? "\(sign)$\(num)" : "\(sign)\(num)"
    }

    public static func formatSignedUSDC(_ value: Double, maxDecimals: Int = 2, withSymbol: Bool = true) -> String {
        let num = format(abs(value), maxDecimals: maxDecimals)
        if num == "0" {
            return withSymbol ? "$0" : "0"
        }
        let sign = value >= 0 ? "+" : "-"
        return withSymbol ? "\(sign)$\(num)" : "\(sign)\(num)"
    }

    public static func formatPercent(_ value: Double, maxDecimals: Int = 2, signed: Bool = false) -> String {
        let num = format(abs(value), maxDecimals: maxDecimals)
        if num == "0" {
            return "0%"
        }
        if value < 0 {
            return "-\(num)%"
        }
        return signed ? "+\(num)%" : "\(num)%"
    }

    public static func formatCompactUSD(_ value: Double) -> String {
        guard value.isFinite else { return "$0" }
        let absVal = abs(value)
        let sign = value < 0 ? "-" : ""
        if absVal >= 1_000_000_000 {
            return "\(sign)$\(format(absVal / 1_000_000_000, maxDecimals: 2))B"
        }
        if absVal >= 1_000_000 {
            return "\(sign)$\(format(absVal / 1_000_000, maxDecimals: 2))M"
        }
        if absVal >= 1_000 {
            return "\(sign)$\(format(absVal / 1_000, maxDecimals: 2))K"
        }
        return "\(sign)$\(format(absVal, maxDecimals: 2))"
    }
}
