import SwiftUI

struct TradeView: View {
    @Bindable var store: TradingStore
    var onTapPair: () -> Void = {}
    @State var selectedSide: TradeSide = .long
    @State var orderType: OrderType = .limit
    @State private var marginMode: MarginMode = .cross
    @State var priceText: String = ""
    @State private var sizeText: String = "100"
    @State private var sliderPercent: Double = 0
    @FocusState private var isSizeFocused: Bool
    @State private var reduceOnly: Bool = false
    @State private var tif: TimeInForce = .gtc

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
                let targetUSDC = maxOrderUSDC * (clamped / 100.0)
                sizeText = TrimNumberFormatter.format(targetUSDC, maxDecimals: 2)
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 1) {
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
        .onAppear {
            if priceText.isEmpty && store.activeTicker.markPrice > 0 {
                priceText = TrimNumberFormatter.formatPrice(store.activeTicker.markPrice, decimals: store.activeTicker.priceDecimals)
            }
        }
        .onChange(of: store.activeTicker.symbol) { _, _ in
            priceText = TrimNumberFormatter.formatPrice(store.activeTicker.markPrice, decimals: store.activeTicker.priceDecimals)
            if sliderPercent > 0 {
                let targetUSDC = maxOrderUSDC * (sliderPercent / 100.0)
                sizeText = TrimNumberFormatter.format(targetUSDC, maxDecimals: 2)
            }
        }
        .onChange(of: store.activeTicker.markPrice) { _, newPrice in
            if priceText.isEmpty && newPrice > 0 {
                priceText = TrimNumberFormatter.formatPrice(newPrice, decimals: store.activeTicker.priceDecimals)
            }
        }
    }

    private var orderEntryColumn: some View {
        let estimate = OrderEntryEstimate(
            priceText: priceText,
            sizeText: sizeText,
            fallbackPrice: store.activeTicker.markPrice,
            maxLeverage: store.activeTicker.maxLeverage,
            side: selectedSide
        )

        return VStack(alignment: .leading, spacing: 5) {
            sideToggleRow
            availableBalanceRow
            if orderType == .limit {
                priceInputField
            }
            sizeInputField
            sizeSliderRow
            orderOptionsSection
            orderSummarySection(estimate)
            placeOrderButton(estimate)
        }
    }

    private var sideToggleRow: some View {
        HStack(spacing: 0) {
            sideSegment(.long, store.t(.buyLong))
            sideSegment(.short, store.t(.sellShort))
        }
        .background(DesignTokens.surfaceInput)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
    }

    private var availableBalanceRow: some View {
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
    }

    private var priceStep: Double {
        store.selectedTickSize > 0 ? store.selectedTickSize : pow(10.0, -Double(store.activeTicker.priceDecimals))
    }

    private func stepPrice(by direction: Double) {
        let parsed = TrimNumberFormatter.parseGrouped(priceText)
        let base = parsed > 0 ? parsed : (store.orderBook.midPrice > 0 ? store.orderBook.midPrice : store.activeTicker.markPrice)
        let step = priceStep
        let next = max(0, base + (step * direction))
        let decimals = max(store.activeTicker.priceDecimals, store.tickDecimals(for: step))
        priceText = TrimNumberFormatter.formatPrice(next, decimals: decimals)
    }

    private func stepSize(by direction: Double) {
        isSizeFocused = false
        let current = max(0, TrimNumberFormatter.parseGrouped(sizeText))
        let step: Double = 10
        let next = max(0, current + (step * direction))
        sizeText = TrimNumberFormatter.format(next, maxDecimals: 2)
        sliderPercent = maxOrderUSDC > 0 ? min(100, max(0, (next / maxOrderUSDC) * 100.0)) : 0
    }

    private func stepButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(DesignTokens.textPrimary)
                .frame(width: 22, height: 22)
                .background(DesignTokens.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(DesignTokens.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var priceInputField: some View {
        HStack(spacing: 4) {
            stepButton(systemName: "minus") { stepPrice(by: -1) }
            TextField(store.t(.priceUSDC), text: $priceText)
                .keyboardType(.decimalPad)
                .font(.system(size: 12))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .multilineTextAlignment(.center)
                .frame(minWidth: 0, maxWidth: .infinity)
            Button(store.t(.mid)) {
                priceText = TrimNumberFormatter.formatPrice(store.orderBook.midPrice, decimals: store.activeTicker.priceDecimals)
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(DesignTokens.accentTeal)
            stepButton(systemName: "plus") { stepPrice(by: 1) }
        }
        .tradingInputFieldStyle(horizontalPadding: 5, verticalPadding: 4)
    }

    private var sizeInputField: some View {
        HStack(spacing: 4) {
            stepButton(systemName: "minus") { stepSize(by: -1) }
            TextField(store.t(.size), text: $sizeText)
                .keyboardType(.decimalPad)
                .focused($isSizeFocused)
                .font(.system(size: 12))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .multilineTextAlignment(.center)
                .frame(minWidth: 0, maxWidth: .infinity)
                .onChange(of: sizeText) { _, newValue in
                    guard isSizeFocused else { return }
                    let val = TrimNumberFormatter.parseGrouped(newValue)
                    sliderPercent = maxOrderUSDC > 0 ? min(100, max(0, (val / maxOrderUSDC) * 100.0)) : 0
                }
            Text("USDC")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(DesignTokens.textSecondary)
            stepButton(systemName: "plus") { stepSize(by: 1) }
        }
        .tradingInputFieldStyle(horizontalPadding: 5, verticalPadding: 4)
    }

    private var sizeSliderRow: some View {
        HStack(spacing: 6) {
            Slider(value: sliderBinding, in: 0...100, step: 1)
                .tint(selectedSide.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                .disabled(maxOrderUSDC <= 0)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0).onChanged { _ in
                        isSizeFocused = false
                    }
                )
            Text("\(Int(sliderPercent))%")
                .font(.system(size: 10))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .frame(width: 32, alignment: .trailing)
        }
    }

    private var orderOptionsSection: some View {
        VStack(spacing: 5) {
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
        }
    }

    private func orderSummarySection(_ estimate: OrderEntryEstimate) -> some View {
        VStack(spacing: 4) {
            summaryRow(store.t(.size), "\(TrimNumberFormatter.formatSize(estimate.coinSize, maxDecimals: 5)) \(store.activeTicker.baseAsset)")
            summaryRow(store.t(.liqPrice), TrimNumberFormatter.formatPrice(estimate.liquidationPrice, decimals: store.activeTicker.priceDecimals), valueColor: DesignTokens.accentCoral)
            summaryRow(store.t(.orderValue), TrimNumberFormatter.formatUSDC(estimate.orderValueUSDC))
            summaryRow(store.t(.marginRequired), TrimNumberFormatter.formatUSDC(estimate.requiredMarginUSDC))
        }
    }

    private func placeOrderButton(_ estimate: OrderEntryEstimate) -> some View {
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

private struct OrderEntryEstimate {
    let price: Double
    let orderValueUSDC: Double
    let coinSize: Double
    let requiredMarginUSDC: Double
    let liquidationPrice: Double

    var hasSize: Bool { orderValueUSDC > 0 }

    init(priceText: String, sizeText: String, fallbackPrice: Double, maxLeverage: Int, side: TradeSide) {
        let parsedPrice = TrimNumberFormatter.parseGrouped(priceText)
        let resolvedPrice = parsedPrice > 0 ? parsedPrice : fallbackPrice
        let resolvedUSDC = max(0, TrimNumberFormatter.parseGrouped(sizeText))
        self.price = resolvedPrice
        self.orderValueUSDC = resolvedUSDC
        self.coinSize = resolvedPrice > 0 ? resolvedUSDC / resolvedPrice : 0
        self.requiredMarginUSDC = resolvedUSDC / Double(max(maxLeverage, 1))
        self.liquidationPrice = Position.estimatedLiquidationPrice(entryPrice: resolvedPrice, side: side)
    }
}
