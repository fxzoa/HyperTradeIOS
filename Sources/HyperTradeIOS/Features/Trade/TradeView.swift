import SwiftUI

struct TradeView: View {
    @Bindable var store: TradingStore
    var onTapPair: () -> Void = {}
    @State private var selectedSide: TradeSide = .long
    @State private var orderType: OrderType = .limit
    @State private var marginMode: MarginMode = .cross
    @State private var priceText: String = "0.22782"
    @State private var sizeText: String = "100"
    @State private var sliderPercent: Double = 0
    @State private var isUpdatingFromSlider: Bool = false
    @State private var reduceOnly: Bool = false
    @State private var tif: TimeInForce = .gtc

    private let tickOptions: [Double] = [0.00001, 0.0001, 0.001, 0.01, 0.1, 1, 10]

    private var maxOrderUSDC: Double {
        let leverage = Double(max(store.activeTicker.maxLeverage, 1))
        let base = store.account.availableUSDC
        return max(0, base * leverage)
    }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: { sliderPercent },
            set: { newPct in
                let clamped = min(100, max(0, newPct))
                sliderPercent = clamped
                isUpdatingFromSlider = true
                let targetUSDC = maxOrderUSDC * (clamped / 100.0)
                sizeText = TrimNumberFormatter.format(targetUSDC, maxDecimals: 2)
                isUpdatingFromSlider = false
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 5) {
                PairHeaderView(store: store, showStatsButton: false, onTapPair: onTapPair) {
                    HStack(spacing: 3) {
                        pickerPill(orderType == .limit ? store.t(.limitOrder) : store.t(.marketOrder)) {
                            orderType = orderType == .limit ? .market : .limit
                        }
                        pickerPill(marginMode == .cross ? store.t(.crossMargin) : store.t(.isolatedMargin)) {
                            marginMode = marginMode == .cross ? .isolated : .cross
                        }
                        pickerPill("\(store.activeTicker.maxLeverage)x") {}
                    }
                }

                HStack(alignment: .top, spacing: 6) {
                    orderEntryColumn
                        .frame(maxWidth: .infinity)
                        .layoutPriority(1.2)

                    orderBookColumn
                        .frame(width: 152)
                }
                .padding(.horizontal, 6)

                SharedLedgerView(store: store)
                    .padding(.bottom, 10)
            }
        }
        .onChange(of: store.activeTicker.symbol) { _, _ in
            priceText = TrimNumberFormatter.formatPrice(store.activeTicker.markPrice, decimals: store.activeTicker.priceDecimals)
            if sliderPercent > 0 {
                let targetUSDC = maxOrderUSDC * (sliderPercent / 100.0)
                sizeText = TrimNumberFormatter.format(targetUSDC, maxDecimals: 2)
            }
        }
    }

    private var orderEntryColumn: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 0) {
                sideSegment(.long, store.t(.buyLong))
                sideSegment(.short, store.t(.sellShort))
            }
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))

            HStack {
                Text(store.t(.available))
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Text("\(TrimNumberFormatter.formatUSDC(store.account.availableUSDC, maxDecimals: 2, withSymbol: false)) USDC")
                    .font(.system(size: 10, weight: .medium))
                    .tabularNumber()
                    .foregroundStyle(store.account.availableUSDC > 0 ? DesignTokens.textPrimary : DesignTokens.accentCoral)
            }

            if orderType == .limit {
                HStack {
                    TextField(store.t(.priceUSDC), text: $priceText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 12))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                    Button(store.t(.mid)) {
                        priceText = TrimNumberFormatter.formatPrice(store.orderBook.midPrice, decimals: store.activeTicker.priceDecimals)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DesignTokens.accentTeal)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(DesignTokens.surfaceInput)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: DesignTokens.controlRadius).stroke(DesignTokens.border, lineWidth: 1))
            }

            HStack {
                TextField(store.t(.size), text: $sizeText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 12))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
                    .onChange(of: sizeText) { _, newValue in
                        guard !isUpdatingFromSlider else { return }
                        let val = Double(newValue) ?? 0
                        if maxOrderUSDC > 0 {
                            sliderPercent = min(100, max(0, (val / maxOrderUSDC) * 100.0))
                        }
                    }
                Text("USDC")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.controlRadius).stroke(DesignTokens.border, lineWidth: 1))

            HStack(spacing: 6) {
                Slider(value: sliderBinding, in: 0...100, step: 1)
                    .tint(selectedSide.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                Text("\(Int(sliderPercent))%")
                    .font(.system(size: 10))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
                    .frame(width: 32, alignment: .trailing)
            }

            Toggle(store.t(.reduceOnly), isOn: $reduceOnly)
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
                .tint(DesignTokens.accentTeal)

            HStack {
                Text(store.t(.tif))
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Menu(tif.rawValue) {
                    ForEach(TimeInForce.allCases, id: \.self) { item in
                        Button(item.rawValue) { tif = item }
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.textPrimary)
            }

            let estimate = OrderEntryEstimate(
                priceText: priceText,
                sizeText: sizeText,
                fallbackPrice: store.activeTicker.markPrice,
                maxLeverage: store.activeTicker.maxLeverage,
                side: selectedSide
            )

            VStack(spacing: 4) {
                summaryRow(store.t(.obSize), "\(TrimNumberFormatter.formatSize(estimate.coinSize, maxDecimals: 5)) \(store.activeTicker.baseAsset)")
                summaryRow(store.t(.liqPrice), TrimNumberFormatter.formatPrice(estimate.liquidationPrice, decimals: store.activeTicker.priceDecimals), valueColor: DesignTokens.accentCoral)
                summaryRow(store.t(.orderValue), TrimNumberFormatter.formatUSDC(estimate.orderValueUSDC))
                summaryRow(store.t(.marginRequired), TrimNumberFormatter.formatUSDC(estimate.requiredMarginUSDC))
            }

            Button {
                store.submitOrder(
                    side: selectedSide,
                    type: orderType,
                    price: estimate.price,
                    size: estimate.coinSize,
                    reduceOnly: reduceOnly,
                    tif: tif
                )
            } label: {
                Text(store.t(.placeOrder))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(estimate.hasSize ? Color.white : DesignTokens.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        estimate.hasSize
                            ? (selectedSide.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            : DesignTokens.disabledCTA
                    )
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
            }
            .disabled(!estimate.hasSize)
        }
    }

    private var orderBookColumn: some View {
        let priceDecimals = max(store.tickDecimals(for: store.selectedTickSize), 0)
        return VStack(spacing: 4) {
            HStack {
                Text(store.t(.obPrice))
                Spacer()
                Text(store.t(.obSize))
            }
            .font(.system(size: 10))
            .foregroundStyle(DesignTokens.textSecondary)

            if store.orderBookDisplayMode != .bidsOnly {
                ForEach(store.orderBook.asks) { level in
                    orderBookRow(level, decimals: priceDecimals)
                }
            }

            Text("$\(TrimNumberFormatter.formatPrice(store.orderBook.midPrice, decimals: priceDecimals))")
                .font(.system(size: 14, weight: .bold))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .padding(.vertical, 4)

            if store.orderBookDisplayMode != .asksOnly {
                ForEach(store.orderBook.bids) { level in
                    orderBookRow(level, decimals: priceDecimals)
                }
            }

            HStack(spacing: 6) {
                Menu {
                    ForEach(tickOptions, id: \.self) { opt in
                        Button(store.formatTick(opt)) {
                            store.updateTickSize(opt)
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(store.formatTick(store.selectedTickSize))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.textPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(DesignTokens.surfaceInput)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Spacer()

                modeIcon(.split, systemName: "rectangle.split.1x2")
                modeIcon(.asksOnly, systemName: "rectangle.topthird.inset.filled")
                modeIcon(.bidsOnly, systemName: "rectangle.bottomthird.inset.filled")
            }
            .padding(.top, 4)
        }
        .padding(8)
        .tradingCardStyle()
    }

    private func modeIcon(_ mode: OrderBookDisplayMode, systemName: String) -> some View {
        Button {
            store.orderBookDisplayMode = mode
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 11))
                .foregroundStyle(store.orderBookDisplayMode == mode ? DesignTokens.accentTeal : DesignTokens.textTertiary)
        }
    }

    private func orderBookRow(_ level: OrderBookLevel, decimals: Int) -> some View {
        Button {
            orderType = .limit
            priceText = TrimNumberFormatter.formatPrice(level.price, decimals: decimals)
        } label: {
            ZStack(alignment: .trailing) {
                GeometryReader { geo in
                    let barWidth = max(4, geo.size.width * level.depthRatio)
                    Rectangle()
                        .fill(level.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                        .frame(width: barWidth)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                HStack {
                    Text(TrimNumberFormatter.formatPrice(level.price, decimals: decimals))
                        .foregroundStyle(level.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                    Spacer()
                    Text(TrimNumberFormatter.formatInteger(level.sizeUSDC))
                        .foregroundStyle(DesignTokens.textPrimary)
                }
                .font(.system(size: 11))
                .tabularNumber()
                .padding(.horizontal, 2)
            }
            .frame(height: 19)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sideSegment(_ side: TradeSide, _ title: String) -> some View {
        Button {
            selectedSide = side
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(
                    selectedSide == side
                        ? (side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        : DesignTokens.textSecondary
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    selectedSide == side
                        ? (side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                        : .clear
                )
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
        }
    }

    private func pickerPill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(title)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7))
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(DesignTokens.textPrimary)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(DesignTokens.border, lineWidth: 1))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func summaryRow(_ label: String, _ value: String, valueColor: Color = DesignTokens.textPrimary) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 10, weight: .medium))
                .tabularNumber()
                .foregroundStyle(valueColor)
        }
    }
}

private struct OrderEntryEstimate {
    let price: Double
    let orderValueUSDC: Double
    let coinSize: Double
    let requiredMarginUSDC: Double
    let liquidationPrice: Double

    var hasSize: Bool { orderValueUSDC > 0 }

    init(priceText: String, sizeText: String, fallbackPrice: Double, maxLeverage: Int, side: TradeSide) {
        let resolvedPrice = Double(priceText) ?? fallbackPrice
        let resolvedUSDC = Double(sizeText) ?? 0
        self.price = resolvedPrice
        self.orderValueUSDC = resolvedUSDC
        self.coinSize = resolvedPrice > 0 ? resolvedUSDC / resolvedPrice : 0
        self.requiredMarginUSDC = resolvedUSDC / Double(max(maxLeverage, 1))
        self.liquidationPrice = Position.estimatedLiquidationPrice(entryPrice: resolvedPrice, side: side)
    }
}
