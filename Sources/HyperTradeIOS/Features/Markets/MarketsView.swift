import SwiftUI

enum MarketSubTab: Hashable {
    case chart, orderBook, funding
}

struct MarketsView: View {
    @Bindable var store: TradingStore
    var onTapPair: () -> Void = {}
    @State private var subTab: MarketSubTab = .chart

    var body: some View {
        ScrollView {
            VStack(spacing: 5) {
                PairHeaderView(store: store, showStatsButton: true, onTapPair: onTapPair)

                HStack(spacing: 14) {
                    tabButton(.chart, store.t(.subChart))
                    tabButton(.orderBook, store.t(.subOrderBook))
                    tabButton(.funding, store.t(.subFunding))
                    Spacer()
                }
                .padding(.horizontal, 8)

                switch subTab {
                case .chart:
                    CandlestickChartCard(store: store)
                        .padding(.horizontal, 6)
                case .funding:
                    FundingChartCard(store: store, points: store.fundingPoints)
                        .padding(.horizontal, 6)
                case .orderBook:
                    CompactBookCard(store: store)
                        .padding(.horizontal, 6)
                }

                SharedLedgerView(store: store)
                    .padding(.bottom, 10)
            }
        }
    }

    private func tabButton(_ tab: MarketSubTab, _ title: String) -> some View {
        Button {
            subTab = tab
        } label: {
            VStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13, weight: subTab == tab ? .semibold : .regular))
                    .foregroundStyle(subTab == tab ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                Rectangle()
                    .fill(subTab == tab ? DesignTokens.accentTeal : .clear)
                    .frame(height: 2)
            }
        }
    }
}

private struct CandlestickChartCard: View {
    @Bindable var store: TradingStore
    private let timeframes = ["5m", "15m", "1H", "4H", "1D", "1W"]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(store.activeTicker.symbol) · \(store.activeTimeframe)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)

                Menu {
                    ForEach(ChartStyleType.allCases) { style in
                        Button {
                            store.chartStyle = style
                        } label: {
                            HStack {
                                Text(chartStyleLabel(style))
                                if store.chartStyle == style {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.accentTeal)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(DesignTokens.surfaceInput)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Spacer()
                Text(TrimNumberFormatter.formatChartPrice(store.activeTicker.markPrice, decimals: store.activeTicker.priceDecimals))
                    .font(.system(size: 12, weight: .bold))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.accentTeal)
            }

            // Timeframe selector + MA / BB toggles
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(timeframes, id: \.self) { tf in
                        let isActive = store.activeTimeframe == tf
                        Button {
                            store.selectTimeframe(tf)
                        } label: {
                            Text(tf)
                                .font(.system(size: 10, weight: isActive ? .bold : .medium))
                                .foregroundStyle(isActive ? DesignTokens.accentTeal : DesignTokens.textSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(isActive ? DesignTokens.accentTealMuted : DesignTokens.surfaceInput)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }

                    Divider().frame(height: 14).background(DesignTokens.border)

                    Button {
                        store.showMA.toggle()
                    } label: {
                        Text("MA")
                            .font(.system(size: 10, weight: store.showMA ? .bold : .medium))
                            .foregroundStyle(store.showMA ? DesignTokens.accentAmber : DesignTokens.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(store.showMA ? DesignTokens.accentAmber.opacity(0.18) : DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }

                    Button {
                        store.showBB.toggle()
                    } label: {
                        Text("BB")
                            .font(.system(size: 10, weight: store.showBB ? .bold : .medium))
                            .foregroundStyle(store.showBB ? DesignTokens.accentBlue : DesignTokens.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(store.showBB ? DesignTokens.accentBlue.opacity(0.18) : DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }

            let displayCandles = store.chartStyle == .heikinAshi ? makeHeikinAshi(store.candles) : store.candles
            let minLow = displayCandles.map(\.low).min() ?? 0
            let maxHigh = displayCandles.map(\.high).max() ?? 1
            let span = max(maxHigh - minLow, 0.0001)

            HStack(spacing: 4) {
                Canvas { context, size in
                    guard displayCandles.count > 1 else { return }
                    let chartHeight = size.height * 0.78
                    let volHeight = size.height * 0.16
                    let maxVol = max(displayCandles.map(\.volume).max() ?? 1, 1)
                    let stepX = size.width / CGFloat(displayCandles.count)

                    // Subtle horizontal grid lines
                    for i in 0...3 {
                        let y = chartHeight * (CGFloat(i) / 3.0)
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(grid, with: .color(DesignTokens.border.opacity(0.45)), style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
                    }

                    // Current mark price dashed line
                    let markY = chartHeight * (1 - CGFloat((store.activeTicker.markPrice - minLow) / span))
                    if markY >= 0 && markY <= chartHeight {
                        var markLine = Path()
                        markLine.move(to: CGPoint(x: 0, y: markY))
                        markLine.addLine(to: CGPoint(x: size.width, y: markY))
                        context.stroke(markLine, with: .color(DesignTokens.accentTeal.opacity(0.75)), style: StrokeStyle(lineWidth: 0.8, dash: [4, 3]))
                    }

                    for (i, c) in displayCandles.enumerated() {
                        let x = CGFloat(i) * stepX + stepX / 2
                        let yHigh = chartHeight * (1 - CGFloat((c.high - minLow) / span))
                        let yLow = chartHeight * (1 - CGFloat((c.low - minLow) / span))
                        let yOpen = chartHeight * (1 - CGFloat((c.open - minLow) / span))
                        let yClose = chartHeight * (1 - CGFloat((c.close - minLow) / span))
                        let isBull = c.close >= c.open
                        let color = isBull ? DesignTokens.accentTeal : DesignTokens.accentCoral

                        var wick = Path()
                        wick.move(to: CGPoint(x: x, y: yHigh))
                        wick.addLine(to: CGPoint(x: x, y: yLow))
                        context.stroke(wick, with: .color(color), lineWidth: 1)

                        let top = min(yOpen, yClose)
                        let bodyH = max(2, abs(yClose - yOpen))
                        let rect = CGRect(x: x - stepX * 0.3, y: top, width: stepX * 0.6, height: bodyH)
                        context.fill(Path(rect), with: .color(color))

                        let vh = volHeight * CGFloat(c.volume / maxVol)
                        let vRect = CGRect(x: x - stepX * 0.28, y: size.height - vh, width: stepX * 0.56, height: vh)
                        context.fill(Path(vRect), with: .color(color.opacity(0.35)))
                    }

                    // Simple MA(7) overlay
                    if store.showMA {
                        let maPoints = ChartIndicators.movingAverage(candles: displayCandles, period: 7)
                        if let first = maPoints.first {
                            var maPath = Path()
                            maPath.move(to: CGPoint(x: CGFloat(first.index) * stepX + stepX / 2, y: chartHeight * (1 - CGFloat((first.value - minLow) / span))))
                            for pt in maPoints.dropFirst() {
                                let x = CGFloat(pt.index) * stepX + stepX / 2
                                let y = chartHeight * (1 - CGFloat((pt.value - minLow) / span))
                                maPath.addLine(to: CGPoint(x: x, y: y))
                            }
                            context.stroke(maPath, with: .color(DesignTokens.accentAmber), lineWidth: 1.5)
                        }
                    }

                    // Simple Bollinger Bands (20, 2σ) overlay with middle (20SMA) center line
                    if store.showBB {
                        let bands = ChartIndicators.bollingerBands(candles: displayCandles, period: 20, multiplier: 2.0)
                        if let first = bands.first {
                            var upperPath = Path()
                            var middlePath = Path()
                            var lowerPath = Path()
                            let firstX = CGFloat(first.index) * stepX + stepX / 2
                            upperPath.move(to: CGPoint(x: firstX, y: chartHeight * (1 - CGFloat((first.upper - minLow) / span))))
                            middlePath.move(to: CGPoint(x: firstX, y: chartHeight * (1 - CGFloat((first.middle - minLow) / span))))
                            lowerPath.move(to: CGPoint(x: firstX, y: chartHeight * (1 - CGFloat((first.lower - minLow) / span))))
                            for b in bands.dropFirst() {
                                let x = CGFloat(b.index) * stepX + stepX / 2
                                upperPath.addLine(to: CGPoint(x: x, y: chartHeight * (1 - CGFloat((b.upper - minLow) / span))))
                                middlePath.addLine(to: CGPoint(x: x, y: chartHeight * (1 - CGFloat((b.middle - minLow) / span))))
                                lowerPath.addLine(to: CGPoint(x: x, y: chartHeight * (1 - CGFloat((b.lower - minLow) / span))))
                            }
                            context.stroke(upperPath, with: .color(DesignTokens.accentBlue.opacity(0.85)), lineWidth: 1.2)
                            context.stroke(middlePath, with: .color(DesignTokens.accentBlue.opacity(0.95)), style: StrokeStyle(lineWidth: 1.3, dash: [4, 2]))
                            context.stroke(lowerPath, with: .color(DesignTokens.accentBlue.opacity(0.85)), lineWidth: 1.2)
                        }
                    }
                }

                // Right Y-axis price labels aligned exactly with grid and dashed mark-price line
                GeometryReader { geo in
                    let chartHeight = geo.size.height * 0.78
                    let rawMarkY = chartHeight * (1 - CGFloat((store.activeTicker.markPrice - minLow) / span))
                    let clampedMarkY = min(max(8, rawMarkY), max(8, chartHeight - 8))

                    ZStack(alignment: .trailing) {
                        Text(TrimNumberFormatter.formatChartPrice(maxHigh, decimals: store.activeTicker.priceDecimals))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .position(x: geo.size.width / 2, y: 8)

                        Text(TrimNumberFormatter.formatChartPrice(minLow, decimals: store.activeTicker.priceDecimals))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .position(x: geo.size.width / 2, y: max(20, chartHeight - 6))

                        Text(TrimNumberFormatter.formatChartPrice(store.activeTicker.markPrice, decimals: store.activeTicker.priceDecimals))
                            .fontWeight(.bold)
                            .foregroundStyle(DesignTokens.background)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(DesignTokens.accentTeal)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .position(x: geo.size.width / 2, y: clampedMarkY)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .font(.system(size: 9))
                .tabularNumber()
                .frame(width: 56)
            }
            .frame(height: 220)

            if let first = displayCandles.first, let last = displayCandles.last {
                let mid = displayCandles[displayCandles.count / 2]
                HStack {
                    Text(formatJST(first.time))
                    Spacer()
                    Text(formatJST(mid.time))
                    Spacer()
                    Text("\(formatJST(last.time)) (JST)")
                }
                .font(.system(size: 10))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(10)
        .tradingCardStyle()
    }

    private func formatJST(_ date: Date) -> String {
        TrimNumberFormatter.formatJST(date, includeTime: store.activeTimeframe != "1D" && store.activeTimeframe != "1W")
    }

    private func makeHeikinAshi(_ candles: [Candle]) -> [Candle] {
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

    private func chartStyleLabel(_ style: ChartStyleType) -> String {
        switch style {
        case .candles: return store.t(.chartCandles)
        case .heikinAshi: return store.t(.chartHeikinAshi)
        }
    }
}

private enum ChartIndicators {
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
