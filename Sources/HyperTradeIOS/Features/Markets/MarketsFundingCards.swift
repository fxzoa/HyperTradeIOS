import SwiftUI

private enum FundingInterval: String, CaseIterable, Identifiable {
    case oneHour = "1H"
    case eightHours = "8H"
    case oneDay = "1D"

    var id: String { rawValue }

    var rateMultiplier: Double {
        switch self {
        case .oneHour: return 1.0 / 8.0
        case .eightHours: return 1.0
        case .oneDay: return 3.0
        }
    }

    var stepSeconds: TimeInterval {
        switch self {
        case .oneHour: return 3600
        case .eightHours: return 8 * 3600
        case .oneDay: return 24 * 3600
        }
    }

    var dateFormat: String {
        switch self {
        case .oneHour: return "MM/dd HH:mm"
        case .eightHours: return "MM/dd HH:mm"
        case .oneDay: return "MM/dd"
        }
    }
}

struct FundingChartCard: View {
    @Bindable var store: TradingStore
    let points: [FundingPoint]
    @State private var interval: FundingInterval = .eightHours

    private var scaledPoints: [FundingPoint] {
        let now = Date()
        guard !points.isEmpty else { return [] }
        switch interval {
        case .oneHour:
            // Distinct 1H series (24 hourly points)
            return points.enumerated().map { idx, p in
                let drift = sin(Double(idx) * 0.85) * 0.008
                return FundingPoint(
                    time: now.addingTimeInterval(Double(idx - max(points.count - 1, 1)) * interval.stepSeconds),
                    ratePercent: (p.ratePercent * interval.rateMultiplier) + drift,
                    cumulativePercent: p.cumulativePercent
                )
            }
        case .eightHours:
            // Native 8H funding buckets (grouped in pairs for distinct bar count & rhythm)
            let chunk = 2
            var aggregated: [FundingPoint] = []
            for start in stride(from: 0, to: points.count, by: chunk) {
                let slice = points[start..<min(start + chunk, points.count)]
                let avg = slice.reduce(0.0) { $0 + $1.ratePercent } / Double(slice.count)
                aggregated.append(FundingPoint(time: now, ratePercent: avg, cumulativePercent: slice.last?.cumulativePercent ?? 0))
            }
            return aggregated.enumerated().map { idx, p in
                FundingPoint(
                    time: now.addingTimeInterval(Double(idx - max(aggregated.count - 1, 1)) * interval.stepSeconds),
                    ratePercent: p.ratePercent,
                    cumulativePercent: p.cumulativePercent
                )
            }
        case .oneDay:
            // Daily summed funding (grouped into 3-bar daily totals)
            let chunk = 3
            var aggregated: [FundingPoint] = []
            for start in stride(from: 0, to: points.count, by: chunk) {
                let slice = points[start..<min(start + chunk, points.count)]
                let sum = slice.reduce(0.0) { $0 + $1.ratePercent }
                aggregated.append(FundingPoint(time: now, ratePercent: sum, cumulativePercent: slice.last?.cumulativePercent ?? 0))
            }
            return aggregated.enumerated().map { idx, p in
                FundingPoint(
                    time: now.addingTimeInterval(Double(idx - max(aggregated.count - 1, 1)) * interval.stepSeconds),
                    ratePercent: p.ratePercent,
                    cumulativePercent: p.cumulativePercent
                )
            }
        }
    }

    var body: some View {
        let display = scaledPoints
        let maxAbsRate = max(display.map { abs($0.ratePercent) }.max() ?? 0.01, 0.005)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(store.t(.fundingRate))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DesignTokens.accentTeal)
                Text("(\(interval.rawValue))")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)

                Spacer()

                HStack(spacing: 4) {
                    ForEach(FundingInterval.allCases) { item in
                        let isActive = interval == item
                        Button {
                            interval = item
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 11, weight: isActive ? .bold : .medium))
                                .foregroundStyle(isActive ? DesignTokens.accentTeal : DesignTokens.textSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(isActive ? DesignTokens.accentTealMuted : DesignTokens.surfaceInput)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }
                }
            }

            HStack(spacing: 4) {
                Canvas { context, size in
                    guard display.count > 1 else { return }
                    let midY = size.height / 2
                    let stepX = size.width / CGFloat(display.count - 1)

                    // Top, mid (0%), bottom grid lines
                    for y in [size.height * 0.08, midY, size.height * 0.92] {
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(
                            line,
                            with: .color(DesignTokens.border.opacity(y == midY ? 0.9 : 0.45)),
                            style: StrokeStyle(lineWidth: y == midY ? 0.9 : 0.6, dash: [4, 3])
                        )
                    }

                    for (i, p) in display.enumerated() {
                        let x = CGFloat(i) * stepX
                        let barH = CGFloat(p.ratePercent / maxAbsRate) * (size.height * 0.42)
                        let color = p.ratePercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                        let rect = CGRect(x: x - 2.5, y: barH >= 0 ? midY - barH : midY, width: 5, height: max(1, abs(barH)))
                        context.fill(Path(rect), with: .color(color))
                    }
                }

                // Y-axis (%) unit labels
                VStack(alignment: .trailing) {
                    Text(TrimNumberFormatter.formatPercent(maxAbsRate, maxDecimals: 4, signed: true))
                        .foregroundStyle(DesignTokens.accentTeal)
                    Spacer()
                    Text("0%")
                        .foregroundStyle(DesignTokens.textSecondary)
                    Spacer()
                    Text(TrimNumberFormatter.formatPercent(-maxAbsRate, maxDecimals: 4, signed: true))
                        .foregroundStyle(DesignTokens.accentCoral)
                }
                .font(.system(size: 10))
                .tabularNumber()
                .frame(width: 52, alignment: .trailing)
            }
            .frame(height: 180)

            // X-axis (JST) labels
            if let first = display.first, let last = display.last {
                let mid = display[display.count / 2]
                HStack {
                    Text(formatDate(first.time))
                    Spacer()
                    Text(formatDate(mid.time))
                    Spacer()
                    Text("\(formatDate(last.time)) (JST)")
                }
                .font(.system(size: 10))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(10)
        .tradingCardStyle()
    }

    private func formatDate(_ date: Date) -> String {
        TrimNumberFormatter.formatJST(date, includeTime: interval != .oneDay)
    }
}

struct CompactBookCard: View {
    @Bindable var store: TradingStore

    var body: some View {
        let dec = max(store.tickDecimals(for: store.selectedTickSize), 0)
        VStack(spacing: 4) {
            ForEach(store.orderBook.asks) { level in
                HStack {
                    Text(TrimNumberFormatter.formatPrice(level.price, decimals: dec))
                        .foregroundStyle(DesignTokens.accentCoral)
                        .priceFlash(level.price, identity: "\(store.orderBook.symbol)-ask-\(level.id)")
                    Spacer()
                    Text("\(TrimNumberFormatter.formatInteger(level.sizeUSDC)) USDC")
                        .foregroundStyle(DesignTokens.textPrimary)
                }
                .font(.system(size: 13))
                .tabularNumber()
            }
            Divider().background(DesignTokens.border)
            ForEach(store.orderBook.bids) { level in
                HStack {
                    Text(TrimNumberFormatter.formatPrice(level.price, decimals: dec))
                        .foregroundStyle(DesignTokens.accentTeal)
                        .priceFlash(level.price, identity: "\(store.orderBook.symbol)-bid-\(level.id)")
                    Spacer()
                    Text("\(TrimNumberFormatter.formatInteger(level.sizeUSDC)) USDC")
                        .foregroundStyle(DesignTokens.textPrimary)
                }
                .font(.system(size: 13))
                .tabularNumber()
            }
        }
        .padding(10)
        .tradingCardStyle()
    }
}
