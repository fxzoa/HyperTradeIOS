import SwiftUI

enum MarketSubTab: Hashable {
    case chart, orderBook, trades, funding
}

struct MarketsView: View {
    @Bindable var store: TradingStore
    var onTapPair: () -> Void = {}
    @State private var subTab: MarketSubTab = .chart

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                PairHeaderView(store: store, showSwitch: false, onTapPair: onTapPair)

                // Quick coin switcher strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.markets) { market in
                            let isActive = market.symbol == store.activeTicker.symbol
                            Button {
                                store.selectMarket(symbol: market.symbol)
                            } label: {
                                Text(market.baseAsset)
                                    .font(.system(size: 11, weight: isActive ? .bold : .medium))
                                    .foregroundStyle(isActive ? DesignTokens.accentTeal : DesignTokens.textSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(isActive ? DesignTokens.accentTealMuted : DesignTokens.surfaceInput)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                }

                HStack(spacing: 18) {
                    tabButton(.chart, store.t(.subChart))
                    tabButton(.orderBook, store.t(.subOrderBook))
                    tabButton(.trades, store.t(.subTrades))
                    tabButton(.funding, store.t(.subFunding))
                    Spacer()
                }
                .padding(.horizontal, 12)

                switch subTab {
                case .chart:
                    CandlestickChartCard(store: store)
                        .padding(.horizontal, 12)
                case .funding:
                    FundingChartCard(store: store, points: store.fundingPoints)
                        .padding(.horizontal, 12)
                case .orderBook:
                    CompactBookCard(store: store)
                        .padding(.horizontal, 12)
                case .trades:
                    VStack(spacing: 6) {
                        ForEach(store.tradeHistory) { fill in
                            HStack {
                                Text(String(format: "%.5f", fill.price))
                                    .foregroundStyle(fill.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                                Spacer()
                                Text(String(format: "%.2f", fill.size))
                                    .foregroundStyle(DesignTokens.textPrimary)
                            }
                            .font(.system(size: 12))
                            .tabularNumber()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .tradingCardStyle()
                        }
                    }
                    .padding(.horizontal, 12)
                }

                SharedLedgerView(store: store)
                    .padding(.bottom, 16)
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
    @State private var selectedTimeframe: String = "1H"
    private let timeframes = ["5m", "15m", "1H", "4H", "1D", "1W"]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(store.activeTicker.symbol) · \(selectedTimeframe)")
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
                Text(String(format: "%.\(store.activeTicker.priceDecimals)f", store.activeTicker.markPrice))
                    .font(.system(size: 12, weight: .bold))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.accentTeal)
            }

            // Timeframe selector bar (5m / 15m / 1H / 4H / 1D / 1W)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(timeframes, id: \.self) { tf in
                        let isActive = selectedTimeframe == tf
                        Button {
                            selectedTimeframe = tf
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
                }
            }

            let candles = store.candles
            Canvas { context, size in
                guard candles.count > 1 else { return }
                let minLow = candles.map(\.low).min() ?? 0
                let maxHigh = candles.map(\.high).max() ?? 1
                let span = max(maxHigh - minLow, 0.0001)
                let chartHeight = size.height * 0.78
                let volHeight = size.height * 0.18
                let maxVol = max(candles.map(\.volume).max() ?? 1, 1)
                let stepX = size.width / CGFloat(candles.count)

                if store.chartStyle == .line || store.chartStyle == .baseline {
                    var linePath = Path()
                    for (i, c) in candles.enumerated() {
                        let x = CGFloat(i) * stepX + stepX / 2
                        let y = chartHeight * (1 - CGFloat((c.close - minLow) / span))
                        if i == 0 { linePath.move(to: CGPoint(x: x, y: y)) }
                        else { linePath.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    context.stroke(linePath, with: .color(DesignTokens.accentTeal), lineWidth: 2)
                } else {
                    for (i, c) in candles.enumerated() {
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
                        if store.chartStyle == .hollowCandles && isBull {
                            context.stroke(Path(rect), with: .color(color), lineWidth: 1)
                        } else if store.chartStyle == .bars {
                            var tick = Path()
                            tick.move(to: CGPoint(x: x - stepX * 0.3, y: yOpen))
                            tick.addLine(to: CGPoint(x: x, y: yOpen))
                            tick.move(to: CGPoint(x: x, y: yClose))
                            tick.addLine(to: CGPoint(x: x + stepX * 0.3, y: yClose))
                            context.stroke(tick, with: .color(color), lineWidth: 1.5)
                        } else {
                            context.fill(Path(rect), with: .color(color))
                        }
                    }
                }

                for (i, c) in candles.enumerated() {
                    let x = CGFloat(i) * stepX + stepX / 2
                    let isBull = c.close >= c.open
                    let color = isBull ? DesignTokens.accentTeal : DesignTokens.accentCoral
                    let vh = volHeight * CGFloat(c.volume / maxVol)
                    let vRect = CGRect(x: x - stepX * 0.28, y: size.height - vh, width: stepX * 0.56, height: vh)
                    context.fill(Path(vRect), with: .color(color.opacity(0.35)))
                }
            }
            .frame(height: 220)
        }
        .padding(10)
        .tradingCardStyle()
    }

    private func chartStyleLabel(_ style: ChartStyleType) -> String {
        switch style {
        case .candles: return store.t(.chartCandles)
        case .hollowCandles: return store.t(.chartHollowCandles)
        case .bars: return store.t(.chartBars)
        case .line: return store.t(.chartLine)
        case .baseline: return store.t(.chartBaseline)
        }
    }
}

private struct FundingChartCard: View {
    @Bindable var store: TradingStore
    let points: [FundingPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.t(.fundingRate))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.accentCoral)
                Text("·")
                    .foregroundStyle(DesignTokens.textSecondary)
                Text(store.t(.cumulativeFunding))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Spacer()
                Text("8h")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DesignTokens.accentTeal)
            }

            Canvas { context, size in
                guard points.count > 1 else { return }
                let maxAbsRate = max(points.map { abs($0.ratePercent) }.max() ?? 0.1, 0.1)
                let midY = size.height / 2
                let stepX = size.width / CGFloat(points.count - 1)

                var base = Path()
                base.move(to: CGPoint(x: 0, y: midY))
                base.addLine(to: CGPoint(x: size.width, y: midY))
                context.stroke(base, with: .color(DesignTokens.border), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))

                for (i, p) in points.enumerated() {
                    let x = CGFloat(i) * stepX
                    let barH = CGFloat(p.ratePercent / maxAbsRate) * (size.height * 0.42)
                    let color = p.ratePercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                    let rect = CGRect(x: x - 2, y: barH >= 0 ? midY - barH : midY, width: 4, height: abs(barH))
                    context.fill(Path(rect), with: .color(color))
                }
            }
            .frame(height: 180)
        }
        .padding(10)
        .tradingCardStyle()
    }
}

private struct CompactBookCard: View {
    @Bindable var store: TradingStore

    var body: some View {
        let dec = max(store.tickDecimals(for: store.selectedTickSize), 0)
        VStack(spacing: 4) {
            ForEach(store.orderBook.asks) { level in
                HStack {
                    Text(String(format: "%.\(dec)f", level.price))
                        .foregroundStyle(DesignTokens.accentCoral)
                    Spacer()
                    Text(String(format: "%.0f USDC", level.sizeUSDC))
                        .foregroundStyle(DesignTokens.textPrimary)
                }
                .font(.system(size: 12))
                .tabularNumber()
            }
            Divider().background(DesignTokens.border)
            ForEach(store.orderBook.bids) { level in
                HStack {
                    Text(String(format: "%.\(dec)f", level.price))
                        .foregroundStyle(DesignTokens.accentTeal)
                    Spacer()
                    Text(String(format: "%.0f USDC", level.sizeUSDC))
                        .foregroundStyle(DesignTokens.textPrimary)
                }
                .font(.system(size: 12))
                .tabularNumber()
            }
        }
        .padding(10)
        .tradingCardStyle()
    }
}
