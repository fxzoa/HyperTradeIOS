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

    let tickOptions: [Double] = [0.00001, 0.0001, 0.001, 0.01, 0.1, 1, 10]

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
                    .focused($isSizeFocused)
                    .font(.system(size: 12))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
                    .onChange(of: sizeText) { _, newValue in
                        guard isSizeFocused else { return }
                        let val = TrimNumberFormatter.parseGrouped(newValue)
                        if maxOrderUSDC > 0 {
                            sliderPercent = min(100, max(0, (val / maxOrderUSDC) * 100.0))
                        } else {
                            sliderPercent = 0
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
                summaryRow("Size", "\(TrimNumberFormatter.formatSize(estimate.coinSize, maxDecimals: 5)) \(store.activeTicker.baseAsset)")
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
