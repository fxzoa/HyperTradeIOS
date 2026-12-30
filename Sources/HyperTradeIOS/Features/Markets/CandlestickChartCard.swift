import SwiftUI

struct CandlestickChartCard: View {
    @Bindable var store: TradingStore
    private let timeframes = ChartTimeframe.allCases.map(\.rawValue)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(store.activeTicker.symbol) · \(store.activeTimeframe)")
                    .font(.system(size: 13, weight: .semibold))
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
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.accentTeal)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(DesignTokens.surfaceInput)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Spacer()
                Text(TrimNumberFormatter.formatChartPrice(store.activeTicker.markPrice, decimals: store.activeTicker.priceDecimals))
                    .font(.system(size: 13, weight: .bold))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.accentTeal)
                    .priceFlash(store.activeTicker.markPrice, identity: store.activeTicker.symbol)
            }

            // Timeframe selector + MA / BB toggles
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(timeframes, id: \.self) { tf in
                        let isActive = store.activeTimeframe == tf
                        Button {
                            store.selectTimeframe(tf)
                        } label: {
                            Text(tf)
                                .font(.system(size: 11, weight: isActive ? .bold : .medium))
                                .foregroundStyle(isActive ? DesignTokens.accentTeal : DesignTokens.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(isActive ? DesignTokens.accentTealMuted : DesignTokens.surfaceInput)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }

                    Divider().frame(height: 14).background(DesignTokens.border)

                    Button {
                        store.showMA.toggle()
                    } label: {
                        Text("MA")
                            .font(.system(size: 11, weight: store.showMA ? .bold : .medium))
                            .foregroundStyle(store.showMA ? DesignTokens.accentAmber : DesignTokens.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(store.showMA ? DesignTokens.accentAmber.opacity(0.18) : DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }

                    Button {
                        store.showBB.toggle()
                    } label: {
                        Text("BB")
                            .font(.system(size: 11, weight: store.showBB ? .bold : .medium))
                            .foregroundStyle(store.showBB ? DesignTokens.accentBlue : DesignTokens.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(store.showBB ? DesignTokens.accentBlue.opacity(0.18) : DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }

            let displayCandles = store.chartStyle == .heikinAshi ? ChartIndicators.heikinAshi(candles: store.candles) : store.candles
            let minLow = displayCandles.map(\.low).min() ?? 0
            let maxHigh = displayCandles.map(\.high).max() ?? 1
            let span = max(maxHigh - minLow, 0.0001)

            HStack(spacing: 4) {
                Canvas { context, size in
                    guard displayCandles.count > 1 else { return }
                    let layout = ChartCanvasLayout(
                        size: size,
                        candleCount: displayCandles.count,
                        minLow: minLow,
                        span: span
                    )
                    drawGrid(in: &context, layout: layout)
                    drawMarkLine(in: &context, layout: layout, markPrice: store.activeTicker.markPrice)
                    drawCandlesAndVolume(in: &context, layout: layout, candles: displayCandles)
                    if store.showMA {
                        drawMovingAverage(in: &context, layout: layout, candles: displayCandles)
                    }
                    if store.showBB {
                        drawBollingerBands(in: &context, layout: layout, candles: displayCandles)
                    }
                    if store.settings.showChartTrades {
                        drawTradeMarkers(in: &context, layout: layout, candles: displayCandles)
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
                            .priceFlash(maxHigh, identity: "\(store.activeTicker.symbol)-\(store.activeTimeframe)-high", cornerRadius: 3)
                            .position(x: geo.size.width / 2, y: 8)

                        Text(TrimNumberFormatter.formatChartPrice(minLow, decimals: store.activeTicker.priceDecimals))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .priceFlash(minLow, identity: "\(store.activeTicker.symbol)-\(store.activeTimeframe)-low", cornerRadius: 3)
                            .position(x: geo.size.width / 2, y: max(20, chartHeight - 6))

                        Text(TrimNumberFormatter.formatChartPrice(store.activeTicker.markPrice, decimals: store.activeTicker.priceDecimals))
                            .fontWeight(.bold)
                            .foregroundStyle(DesignTokens.background)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(DesignTokens.accentTeal)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .priceFlash(store.activeTicker.markPrice, identity: store.activeTicker.symbol, cornerRadius: 3)
                            .position(x: geo.size.width / 2, y: clampedMarkY)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .font(.system(size: 10))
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
                .font(.system(size: 11))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(10)
        .tradingCardStyle()
    }

    private func formatJST(_ date: Date) -> String {
        TrimNumberFormatter.formatJST(
            date,
            includeTime: (ChartTimeframe(rawValue: store.activeTimeframe) ?? .h1).includesTimeInLabel
        )
    }

    private func chartStyleLabel(_ style: ChartStyleType) -> String {
        switch style {
        case .candles: return store.t(.chartCandles)
        case .heikinAshi: return store.t(.chartHeikinAshi)
        }
    }

    private func drawGrid(in context: inout GraphicsContext, layout: ChartCanvasLayout) {
        for i in 0...3 {
            let y = layout.chartHeight * (CGFloat(i) / 3.0)
            var grid = Path()
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: layout.size.width, y: y))
            context.stroke(grid, with: .color(DesignTokens.border.opacity(0.45)), style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
        }
    }

    private func drawMarkLine(in context: inout GraphicsContext, layout: ChartCanvasLayout, markPrice: Double) {
        let markY = layout.y(for: markPrice)
        guard markY >= 0 && markY <= layout.chartHeight else { return }
        var markLine = Path()
        markLine.move(to: CGPoint(x: 0, y: markY))
        markLine.addLine(to: CGPoint(x: layout.size.width, y: markY))
        context.stroke(markLine, with: .color(DesignTokens.accentTeal.opacity(0.75)), style: StrokeStyle(lineWidth: 0.8, dash: [4, 3]))
    }

    private func drawCandlesAndVolume(in context: inout GraphicsContext, layout: ChartCanvasLayout, candles: [Candle]) {
        let maxVol = max(candles.map(\.volume).max() ?? 1, 1)
        for (i, c) in candles.enumerated() {
            let x = layout.x(for: i)
            let yHigh = layout.y(for: c.high)
            let yLow = layout.y(for: c.low)
            let yOpen = layout.y(for: c.open)
            let yClose = layout.y(for: c.close)
            let color = c.close >= c.open ? DesignTokens.accentTeal : DesignTokens.accentCoral

            var wick = Path()
            wick.move(to: CGPoint(x: x, y: yHigh))
            wick.addLine(to: CGPoint(x: x, y: yLow))
            context.stroke(wick, with: .color(color), lineWidth: 1)

            let top = min(yOpen, yClose)
            let bodyH = max(2, abs(yClose - yOpen))
            let rect = CGRect(x: x - layout.stepX * 0.3, y: top, width: layout.stepX * 0.6, height: bodyH)
            context.fill(Path(rect), with: .color(color))

            let vh = layout.volHeight * CGFloat(c.volume / maxVol)
            let vRect = CGRect(x: x - layout.stepX * 0.28, y: layout.size.height - vh, width: layout.stepX * 0.56, height: vh)
            context.fill(Path(vRect), with: .color(color.opacity(0.35)))
        }
    }

    private func drawMovingAverage(in context: inout GraphicsContext, layout: ChartCanvasLayout, candles: [Candle]) {
        let maPoints = ChartIndicators.movingAverage(candles: candles, period: 7)
        guard let first = maPoints.first else { return }
        var maPath = Path()
        maPath.move(to: CGPoint(x: layout.x(for: first.index), y: layout.y(for: first.value)))
        for pt in maPoints.dropFirst() {
            maPath.addLine(to: CGPoint(x: layout.x(for: pt.index), y: layout.y(for: pt.value)))
        }
        context.stroke(maPath, with: .color(DesignTokens.accentAmber), lineWidth: 1.5)
    }

    private func drawBollingerBands(in context: inout GraphicsContext, layout: ChartCanvasLayout, candles: [Candle]) {
        let bands = ChartIndicators.bollingerBands(candles: candles, period: 20, multiplier: 2.0)
        guard let first = bands.first else { return }
        var upperPath = Path()
        var middlePath = Path()
        var lowerPath = Path()
        let firstX = layout.x(for: first.index)
        upperPath.move(to: CGPoint(x: firstX, y: layout.y(for: first.upper)))
        middlePath.move(to: CGPoint(x: firstX, y: layout.y(for: first.middle)))
        lowerPath.move(to: CGPoint(x: firstX, y: layout.y(for: first.lower)))
        for b in bands.dropFirst() {
            let x = layout.x(for: b.index)
            upperPath.addLine(to: CGPoint(x: x, y: layout.y(for: b.upper)))
            middlePath.addLine(to: CGPoint(x: x, y: layout.y(for: b.middle)))
            lowerPath.addLine(to: CGPoint(x: x, y: layout.y(for: b.lower)))
        }
        context.stroke(upperPath, with: .color(DesignTokens.accentBlue.opacity(0.85)), lineWidth: 1.2)
        context.stroke(middlePath, with: .color(DesignTokens.accentBlue.opacity(0.95)), style: StrokeStyle(lineWidth: 1.3, dash: [4, 2]))
        context.stroke(lowerPath, with: .color(DesignTokens.accentBlue.opacity(0.85)), lineWidth: 1.2)
    }

    private func drawTradeMarkers(in context: inout GraphicsContext, layout: ChartCanvasLayout, candles: [Candle]) {
        guard let firstTime = candles.first?.time, let lastTime = candles.last?.time else { return }
        let intervalSec = TimeInterval(HyperliquidInfoClient.intervalMilliseconds(store.activeTimeframe)) / 1000.0
        let windowStart = firstTime.addingTimeInterval(-intervalSec)
        let windowEnd = lastTime.addingTimeInterval(intervalSec)

        let relevantFills = store.tradeHistory.filter {
            $0.symbol == store.activeTicker.symbol
                && $0.timestamp >= windowStart
                && $0.timestamp <= windowEnd
        }

        for fill in relevantFills {
            var nearestIdx = 0
            var minDiff = TimeInterval.greatestFiniteMagnitude
            for (idx, candle) in candles.enumerated() {
                let diff = abs(candle.time.timeIntervalSince(fill.timestamp))
                if diff < minDiff {
                    minDiff = diff
                    nearestIdx = idx
                }
            }
            let x = layout.x(for: nearestIdx)
            let y = min(max(6, layout.y(for: fill.price)), max(6, layout.chartHeight - 6))
            let size: CGFloat = 4.5
            var marker = Path()
            if fill.side.isLong {
                marker.move(to: CGPoint(x: x, y: y - size))
                marker.addLine(to: CGPoint(x: x - size, y: y + size))
                marker.addLine(to: CGPoint(x: x + size, y: y + size))
            } else {
                marker.move(to: CGPoint(x: x, y: y + size))
                marker.addLine(to: CGPoint(x: x - size, y: y - size))
                marker.addLine(to: CGPoint(x: x + size, y: y - size))
            }
            marker.closeSubpath()
            let color = fill.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
            context.fill(marker, with: .color(color))
            context.stroke(marker, with: .color(DesignTokens.background), lineWidth: 1)
        }
    }
}

private struct ChartCanvasLayout {
    let size: CGSize
    let chartHeight: CGFloat
    let volHeight: CGFloat
    let stepX: CGFloat
    let minLow: Double
    let span: Double

    init(size: CGSize, candleCount: Int, minLow: Double, span: Double) {
        self.size = size
        self.chartHeight = size.height * 0.78
        self.volHeight = size.height * 0.16
        self.stepX = size.width / CGFloat(candleCount)
        self.minLow = minLow
        self.span = span
    }

    func x(for index: Int) -> CGFloat {
        CGFloat(index) * stepX + stepX / 2
    }

    func y(for price: Double) -> CGFloat {
        chartHeight * (1 - CGFloat((price - minLow) / span))
    }
}
