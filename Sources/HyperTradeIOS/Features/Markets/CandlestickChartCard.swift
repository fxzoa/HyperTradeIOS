import SwiftUI

struct CandlestickChartCard: View {
    @Bindable var store: TradingStore
    /// Resets by itself when a pinch is cancelled, e.g. by the enclosing scroll view.
    @GestureState private var pinchMagnification: CGFloat = 1
    private let timeframes = ChartTimeframe.allCases.map(\.rawValue)
    /// Beyond this span, month and day labels would repeat.
    private static let yearLabelSpan: TimeInterval = 330 * 24 * 60 * 60

    var body: some View {
        // Indicators are computed over the whole series so that they reach the left edge when zoomed in.
        let series = store.chartStyle == .heikinAshi ? ChartIndicators.heikinAshi(candles: store.candles) : store.candles
        let visibleCount = ChartZoom.count(from: zoomBase(available: series.count), magnification: Double(pinchMagnification))
        let displayCandles = Array(series.suffix(visibleCount))
        let firstIndex = series.count - displayCandles.count

        return VStack(alignment: .leading, spacing: 6) {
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
                zoomControls(shown: displayCandles.count, available: series.count)
                Text(TrimNumberFormatter.formatFiveDigitPrice(store.activeTicker.markPrice))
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

                    indicatorToggle("MA", isOn: store.showMA, color: DesignTokens.accentPurple) { store.showMA.toggle() }
                    indicatorToggle("BB", isOn: store.showBB, color: DesignTokens.accentYellow) { store.showBB.toggle() }
                }
            }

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
                    drawCandles(in: &context, layout: layout, candles: displayCandles)
                    drawVolume(in: &context, layout: layout, series: series, firstIndex: firstIndex)
                    if store.showMA {
                        drawMovingAverage(in: &context, layout: layout, series: series, firstIndex: firstIndex)
                    }
                    if store.showBB {
                        drawBollingerBands(in: &context, layout: layout, series: series, firstIndex: firstIndex)
                    }
                    if store.settings.showChartTrades {
                        drawOpenOrderLines(in: &context, layout: layout)
                    }
                }
                .contentShape(Rectangle())
                .simultaneousGesture(
                    MagnifyGesture()
                        .updating($pinchMagnification) { value, state, _ in state = value.magnification }
                        .onEnded { value in
                            store.chartVisibleCandles = ChartZoom.count(
                                from: zoomBase(available: series.count),
                                magnification: Double(value.magnification)
                            )
                        }
                )

                // Right Y-axis price labels aligned exactly with grid and dashed mark-price line
                GeometryReader { geo in
                    let chartHeight = geo.size.height * 0.78
                    let rawMarkY = chartHeight * (1 - CGFloat((store.activeTicker.markPrice - minLow) / span))
                    let clampedMarkY = min(max(8, rawMarkY), max(8, chartHeight - 8))

                    ZStack(alignment: .trailing) {
                        Text(TrimNumberFormatter.formatFiveDigitPrice(maxHigh))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .priceFlash(maxHigh, identity: "\(store.activeTicker.symbol)-\(store.activeTimeframe)-\(displayCandles.count)-high", cornerRadius: 3)
                            .position(x: geo.size.width / 2, y: 8)

                        Text(TrimNumberFormatter.formatFiveDigitPrice(minLow))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .priceFlash(minLow, identity: "\(store.activeTicker.symbol)-\(store.activeTimeframe)-\(displayCandles.count)-low", cornerRadius: 3)
                            .position(x: geo.size.width / 2, y: max(20, chartHeight - 6))

                        Text(TrimNumberFormatter.formatFiveDigitPrice(store.activeTicker.markPrice))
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
                let showYear = last.time.timeIntervalSince(first.time) > Self.yearLabelSpan
                HStack {
                    Text(formatJST(first.time, showYear: showYear))
                    Spacer()
                    Text(formatJST(mid.time, showYear: showYear))
                    Spacer()
                    Text("\(formatJST(last.time, showYear: showYear)) (JST)")
                }
                .font(.system(size: 11))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(10)
        .tradingCardStyle()
    }

    private func formatJST(_ date: Date, showYear: Bool) -> String {
        if showYear {
            return TrimNumberFormatter.formatJSTWithYear(date)
        }
        return TrimNumberFormatter.formatJST(
            date,
            includeTime: (ChartTimeframe(rawValue: store.activeTimeframe) ?? .h1).includesTimeInLabel
        )
    }

    /// The count a zoom step starts from: never more than there is data for.
    private func zoomBase(available: Int) -> Int {
        min(store.chartVisibleCandles, max(available, ChartZoom.minimumCandles))
    }

    private func zoomControls(shown: Int, available: Int) -> some View {
        HStack(spacing: 4) {
            zoomButton(
                systemName: "minus.magnifyingglass",
                label: "Zoom out",
                isEnabled: shown < min(available, ChartZoom.maximumCandles)
            ) {
                store.chartVisibleCandles = ChartZoom.zoomedOut(from: zoomBase(available: available))
            }
            Text("\(shown)")
                .font(.system(size: 11))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textSecondary)
                .frame(minWidth: 24)
            zoomButton(
                systemName: "plus.magnifyingglass",
                label: "Zoom in",
                isEnabled: shown > ChartZoom.minimumCandles
            ) {
                store.chartVisibleCandles = ChartZoom.zoomedIn(from: zoomBase(available: available))
            }
        }
    }

    private func indicatorToggle(_ title: String, isOn: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isOn ? .bold : .medium))
                .foregroundStyle(isOn ? color : DesignTokens.textSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(isOn ? color.opacity(0.18) : DesignTokens.surfaceInput)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }

    private func zoomButton(systemName: String, label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13))
                .foregroundStyle(isEnabled ? DesignTokens.accentTeal : DesignTokens.textTertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(DesignTokens.surfaceInput)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .disabled(!isEnabled)
        .accessibilityLabel(label)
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

    private func drawCandles(in context: inout GraphicsContext, layout: ChartCanvasLayout, candles: [Candle]) {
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
            context.stroke(wick, with: .color(color), lineWidth: layout.wickWidth)

            let top = min(yOpen, yClose)
            let bodyH = max(2, abs(yClose - yOpen))
            let bodyW = max(0.5, layout.stepX * 0.6)
            let rect = CGRect(x: x - bodyW / 2, y: top, width: bodyW, height: bodyH)
            context.fill(Path(rect), with: .color(color))
        }
    }

    /// Volume bars with their 5-candle average.
    private func drawVolume(
        in context: inout GraphicsContext,
        layout: ChartCanvasLayout,
        series: [Candle],
        firstIndex: Int
    ) {
        let candles = series.dropFirst(firstIndex)
        let average = ChartIndicators.movingAverage(candles: series, period: 5, of: \.volume)
            .filter { $0.index >= firstIndex }
        // The average reaches back past the first visible bar, so it can top the visible volumes.
        let maxVol = max(candles.map(\.volume).max() ?? 1, average.map(\.value).max() ?? 1, 1)
        let barW = max(0.5, layout.stepX * 0.56)

        for (i, c) in candles.enumerated() {
            let top = layout.volumeY(for: c.volume, maximum: maxVol)
            let rect = CGRect(x: layout.x(for: i) - barW / 2, y: top, width: barW, height: layout.size.height - top)
            let color = c.close >= c.open ? DesignTokens.accentTeal : DesignTokens.accentCoral
            context.fill(Path(rect), with: .color(color.opacity(0.35)))
        }

        let line = linePath(average, layout: layout, firstIndex: firstIndex) {
            layout.volumeY(for: $0, maximum: maxVol)
        }
        context.stroke(line, with: .color(DesignTokens.accentBlue), lineWidth: 1.2)
    }

    private func linePath(
        _ points: [ChartIndicators.Point],
        layout: ChartCanvasLayout,
        firstIndex: Int,
        y: (Double) -> CGFloat
    ) -> Path {
        var path = Path()
        for (i, point) in points.enumerated() {
            let position = CGPoint(x: layout.x(for: point.index - firstIndex), y: y(point.value))
            if i == 0 {
                path.move(to: position)
            } else {
                path.addLine(to: position)
            }
        }
        return path
    }

    private func drawMovingAverage(
        in context: inout GraphicsContext,
        layout: ChartCanvasLayout,
        series: [Candle],
        firstIndex: Int
    ) {
        let maPoints = ChartIndicators.movingAverage(candles: series, period: 7).filter { $0.index >= firstIndex }
        let path = linePath(maPoints, layout: layout, firstIndex: firstIndex) { layout.y(for: $0) }
        context.stroke(path, with: .color(DesignTokens.accentPurple), lineWidth: 1.5)
    }

    private func drawBollingerBands(
        in context: inout GraphicsContext,
        layout: ChartCanvasLayout,
        series: [Candle],
        firstIndex: Int
    ) {
        let bands = ChartIndicators.bollingerBands(candles: series, period: 20, multiplier: 2.0)
            .filter { $0.index >= firstIndex }
        guard let first = bands.first else { return }
        var upperPath = Path()
        var middlePath = Path()
        var lowerPath = Path()
        let firstX = layout.x(for: first.index - firstIndex)
        upperPath.move(to: CGPoint(x: firstX, y: layout.y(for: first.upper)))
        middlePath.move(to: CGPoint(x: firstX, y: layout.y(for: first.middle)))
        lowerPath.move(to: CGPoint(x: firstX, y: layout.y(for: first.lower)))
        for b in bands.dropFirst() {
            let x = layout.x(for: b.index - firstIndex)
            upperPath.addLine(to: CGPoint(x: x, y: layout.y(for: b.upper)))
            middlePath.addLine(to: CGPoint(x: x, y: layout.y(for: b.middle)))
            lowerPath.addLine(to: CGPoint(x: x, y: layout.y(for: b.lower)))
        }
        context.stroke(upperPath, with: .color(DesignTokens.accentYellow.opacity(0.85)), lineWidth: 1.2)
        context.stroke(middlePath, with: .color(DesignTokens.accentYellow.opacity(0.95)), style: StrokeStyle(lineWidth: 1.3, dash: [4, 2]))
        context.stroke(lowerPath, with: .color(DesignTokens.accentYellow.opacity(0.85)), lineWidth: 1.2)
    }

    private func drawOpenOrderLines(in context: inout GraphicsContext, layout: ChartCanvasLayout) {
        let orders = store.openOrders.filter { $0.baseAsset == store.activeTicker.baseAsset }
        for order in orders {
            let y = layout.y(for: order.triggerPrice ?? order.price)
            guard y >= 0, y <= layout.chartHeight else { continue }
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: layout.size.width, y: y))
            context.stroke(line, with: .color(Color.red), lineWidth: 1)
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

    var wickWidth: CGFloat { min(1, max(0.5, stepX * 0.5)) }

    func x(for index: Int) -> CGFloat {
        CGFloat(index) * stepX + stepX / 2
    }

    func y(for price: Double) -> CGFloat {
        chartHeight * (1 - CGFloat((price - minLow) / span))
    }

    /// Volume bars grow up from the bottom edge.
    func volumeY(for volume: Double, maximum: Double) -> CGFloat {
        size.height - volHeight * CGFloat(volume / maximum)
    }
}
