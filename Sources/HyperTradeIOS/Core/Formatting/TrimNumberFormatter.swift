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

    public static func formatGrouped(_ value: Double, maxDecimals: Int = 5) -> String {
        let base = format(value, maxDecimals: maxDecimals)
        let isNegative = base.hasPrefix("-")
        let unsigned = isNegative ? String(base.dropFirst()) : base
        let parts = unsigned.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let intPart = String(parts[0])
        let groupedInt = insertCommas(intPart)
        let sign = isNegative ? "-" : ""
        if parts.count == 2 {
            return "\(sign)\(groupedInt).\(parts[1])"
        }
        return "\(sign)\(groupedInt)"
    }

    public static func formatInteger(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let rounded = value.rounded()
        if rounded == 0 { return "0" }
        return formatGrouped(rounded, maxDecimals: 0)
    }

    public static func formatIntegerUSDC(_ value: Double, withSymbol: Bool = true) -> String {
        let num = formatInteger(abs(value))
        let sign = value.rounded() < 0 && num != "0" ? "-" : ""
        return withSymbol ? "\(sign)$\(num)" : "\(sign)\(num)"
    }

    public static func formatSignedIntegerUSDC(_ value: Double, withSymbol: Bool = true) -> String {
        let rounded = value.rounded()
        if rounded == 0 {
            return withSymbol ? "$0" : "0"
        }
        let num = formatInteger(abs(rounded))
        let sign = rounded > 0 ? "+" : "-"
        return withSymbol ? "\(sign)$\(num)" : "\(sign)\(num)"
    }

    public static func formatPrice(_ value: Double, decimals: Int = 5) -> String {
        format(value, maxDecimals: decimals)
    }

    public static func formatPriceGrouped(_ value: Double, decimals: Int = 5) -> String {
        formatGrouped(value, maxDecimals: decimals)
    }

    /// Price in position and order lists: at most 5 digits in total and at most 4 after the point.
    /// An integer part longer than 5 digits is shown whole.
    public static func formatLedgerPrice(_ value: Double) -> String {
        formatPriceGrouped(value, decimals: headerPriceDecimals(for: value))
    }

    public static func formatChartPrice(_ value: Double, decimals: Int = 5) -> String {
        if abs(value) >= 100 {
            return formatInteger(value)
        }
        return formatPriceGrouped(value, decimals: decimals)
    }

    public static func formatSize(_ value: Double, maxDecimals: Int = 5) -> String {
        format(value, maxDecimals: maxDecimals)
    }

    public static func formatSizeGrouped(_ value: Double, maxDecimals: Int = 5) -> String {
        formatGrouped(value, maxDecimals: maxDecimals)
    }

    public static func formatUSDC(_ value: Double, maxDecimals: Int = 2, withSymbol: Bool = true) -> String {
        let num = formatGrouped(abs(value), maxDecimals: maxDecimals)
        let sign = value < 0 && num != "0" ? "-" : ""
        return withSymbol ? "\(sign)$\(num)" : "\(sign)\(num)"
    }

    public static func formatSignedUSDC(_ value: Double, maxDecimals: Int = 2, withSymbol: Bool = true) -> String {
        let num = formatGrouped(abs(value), maxDecimals: maxDecimals)
        if num == "0" {
            return withSymbol ? "$0" : "0"
        }
        let sign = value >= 0 ? "+" : "-"
        return withSymbol ? "\(sign)$\(num)" : "\(sign)\(num)"
    }

    private static func insertCommas(_ digits: String) -> String {
        var result = ""
        for (idx, ch) in digits.reversed().enumerated() {
            if idx > 0 && idx % 3 == 0 {
                result.append(",")
            }
            result.append(ch)
        }
        return String(result.reversed())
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

    public static func formatCompactUSD(_ value: Double, maxDecimals: Int = 2) -> String {
        guard value.isFinite else { return "$0" }
        let absVal = abs(value)
        let sign = value < 0 ? "-" : ""
        if absVal >= 1_000_000_000 {
            return "\(sign)$\(format(absVal / 1_000_000_000, maxDecimals: maxDecimals))B"
        }
        if absVal >= 1_000_000 {
            return "\(sign)$\(format(absVal / 1_000_000, maxDecimals: maxDecimals))M"
        }
        if absVal >= 1_000 {
            return "\(sign)$\(format(absVal / 1_000, maxDecimals: maxDecimals))K"
        }
        return "\(sign)$\(format(absVal, maxDecimals: maxDecimals))"
    }

    /// Reads a number the user entered. A comma is never silently dropped, which would turn
    /// "1,5" into 15: it is the decimal separator where the region uses one, and otherwise only
    /// valid between groups of three digits. Returns 0 for anything else.
    public static func parseGrouped(
        _ text: String,
        decimalSeparator: String = Locale.current.decimalSeparator ?? "."
    ) -> Double {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.contains(",") {
            if decimalSeparator == "," {
                cleaned = cleaned.replacingOccurrences(of: ",", with: ".")
            } else if cleaned.range(of: #"^-?\d{1,3}(,\d{3})+(\.\d*)?$"#, options: .regularExpression) != nil {
                cleaned = cleaned.replacingOccurrences(of: ",", with: "")
            } else {
                return 0
            }
        }
        return Double(cleaned) ?? 0
    }

    private static let jstTimeZone = TimeZone(identifier: "Asia/Tokyo")
    private static let jstDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = jstTimeZone
        formatter.dateFormat = "MM/dd"
        return formatter
    }()
    private static let jstDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = jstTimeZone
        formatter.dateFormat = "MM/dd HH:mm"
        return formatter
    }()

    public static func formatJST(_ date: Date, includeTime: Bool) -> String {
        (includeTime ? jstDateTimeFormatter : jstDayFormatter).string(from: date)
    }

    private static let jstYearDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeZone = jstTimeZone
        formatter.dateFormat = "yy/MM/dd"
        return formatter
    }()

    /// For axes long enough that month and day alone would repeat.
    public static func formatJSTWithYear(_ date: Date) -> String {
        jstYearDayFormatter.string(from: date)
    }

    public static func hyperliquidPriceDecimals(for px: Double, szDecimals: Int) -> Int {
        guard px.isFinite, px > 0 else { return 2 }
        let maxDecimals = max(0, 6 - szDecimals)
        let mag = Int(floor(log10(abs(px))))
        let sigDecimals = max(0, 4 - mag)
        return min(sigDecimals, maxDecimals)
    }

    public static func headerPriceDecimals(for price: Double) -> Int {
        let absPrice = abs(price)
        guard absPrice.isFinite, absPrice >= 1 else { return 4 }
        let integerDigits = Int(floor(log10(absPrice))) + 1
        return max(0, min(4, 5 - integerDigits))
    }
}
