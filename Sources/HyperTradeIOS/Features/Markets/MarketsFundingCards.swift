import SwiftUI

struct FundingChartCard: View {
    @Bindable var store: TradingStore
    let points: [FundingPoint]
    @State private var range: FundingRange = .eightHours

    /// Funding settles hourly; this keeps an open tab from falling behind.
    private static let refreshNanoseconds: UInt64 = 5 * 60 * 1_000_000_000

    var body: some View {
        let display = range.points(from: points)
        let maxAbsRate = max(display.map { abs($0.ratePercent) }.max() ?? 0, 0.0001)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(store.t(.fundingRate))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DesignTokens.accentTeal)
                Text("(\(range.lookbackLabel))")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)

                Spacer()

                HStack(spacing: 4) {
                    ForEach(FundingRange.allCases) { item in
                        let isActive = range == item
                        Button {
                            range = item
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
                    let midY = size.height / 2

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

                    guard !display.isEmpty else { return }
                    // One slot per hour, so that the first and last bars are not cut off.
                    let stepX = size.width / CGFloat(display.count)
                    let barW = max(1, min(5, stepX * 0.7))
                    for (i, p) in display.enumerated() {
                        let x = (CGFloat(i) + 0.5) * stepX
                        let barH = CGFloat(p.ratePercent / maxAbsRate) * (size.height * 0.42)
                        let color = p.ratePercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                        let rect = CGRect(x: x - barW / 2, y: barH >= 0 ? midY - barH : midY, width: barW, height: max(1, abs(barH)))
                        context.fill(Path(rect), with: .color(color))
                    }
                }

                // Y-axis (%) unit labels
                VStack(alignment: .trailing) {
                    Text(TrimNumberFormatter.formatPercent(maxAbsRate, maxDecimals: 5, signed: true))
                        .foregroundStyle(DesignTokens.accentTeal)
                    Spacer()
                    Text("0%")
                        .foregroundStyle(DesignTokens.textSecondary)
                    Spacer()
                    Text(TrimNumberFormatter.formatPercent(-maxAbsRate, maxDecimals: 5, signed: true))
                        .foregroundStyle(DesignTokens.accentCoral)
                }
                .font(.system(size: 10))
                .tabularNumber()
                .frame(width: 58, alignment: .trailing)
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
        .task(id: store.activeTicker.symbol) {
            while !Task.isCancelled {
                await store.refreshFundingPointsFromAPI()
                try? await Task.sleep(nanoseconds: Self.refreshNanoseconds)
            }
        }
    }

    private func formatDate(_ date: Date) -> String {
        TrimNumberFormatter.formatJST(date, includeTime: true)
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
