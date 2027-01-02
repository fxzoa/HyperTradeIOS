import SwiftUI

struct TradeView: View {
    @Bindable var store: TradingStore
    var onTapPair: () -> Void = {}
    @FocusState private var isSizeFocused: Bool
    @State private var pendingOrder: OrderRequest?

    private var sliderPercent: Double {
        guard store.maxOrderUSDC > 0 else { return 0 }
        let size = max(0, TrimNumberFormatter.parseGrouped(store.orderDraft.sizeText))
        return min(100, (size / store.maxOrderUSDC * 100.0).rounded())
    }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: { sliderPercent },
            set: { newPct in
                let clamped = min(100, max(0, newPct))
                // The slider position is rounded; writing it back unchanged would alter the typed size.
                guard clamped != sliderPercent else { return }
                let targetUSDC = store.maxOrderUSDC * (clamped / 100.0)
                store.orderDraft.sizeText = TrimNumberFormatter.format(targetUSDC, maxDecimals: 2)
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 1) {
                PairHeaderView(store: store, showStatsButton: false, onTapPair: onTapPair) {
                    HStack(spacing: 3) {
                        pickerPill(store.orderDraft.type == .limit ? store.t(.limitOrder) : store.t(.marketOrder)) {
                            store.orderDraft.type = store.orderDraft.type == .limit ? .market : .limit
                        }
                        infoPill(leverageLabel)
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
            pendingOrder = nil
        }
        .onChange(of: store.walletProfile) { _, _ in
            pendingOrder = nil
        }
        .overlay {
            if let order = pendingOrder {
                OrderConfirmationPopup(
                    order: order,
                    store: store,
                    onCancel: { pendingOrder = nil },
                    onConfirm: {
                        pendingOrder = nil
                        store.submitOrder(order)
                    }
                )
            }
        }
    }

    /// Margin mode and leverage are only known from an existing position on this coin.
    private var leverageLabel: String {
        guard let pos = store.activePosition else { return "\(store.t(.leverageShort)) —" }
        let mode = pos.marginMode == .cross ? store.t(.crossMargin) : store.t(.isolatedMargin)
        return "\(mode) \(pos.leverage)x"
    }

    private var orderEntryColumn: some View {
        VStack(alignment: .leading, spacing: 5) {
            sideToggleRow
            availableBalanceRow
            if store.orderDraft.type == .limit {
                VStack(spacing: 1) {
                    priceInputField
                    largeStepLinks { stepPrice(by: $0) }
                }
            }
            VStack(spacing: 1) {
                sizeInputField
                largeStepLinks { stepSize(by: $0) }
            }
            sizeSliderRow
            orderOptionsSection
            orderSummarySection
            placeOrderButton(store.makeOrderRequest())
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
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text("\(TrimNumberFormatter.formatUSDC(store.account.availableUSDC, maxDecimals: 2, withSymbol: false)) USDC")
                .font(.system(size: 11, weight: .medium))
                .tabularNumber()
                .foregroundStyle(store.account.availableUSDC > 0 ? DesignTokens.textPrimary : DesignTokens.accentCoral)
        }
    }

    private static let priceStepRatio: Double = 0.002
    private static let sizeStepUSDC: Double = 200
    private static let largeStepMultiplier: Double = 5

    private func stepPrice(by direction: Double) {
        let parsed = TrimNumberFormatter.parseGrouped(store.orderDraft.priceText)
        let base = parsed > 0 ? parsed : (store.orderBook.midPrice > 0 ? store.orderBook.midPrice : store.activeTicker.markPrice)
        guard base.isFinite, base > 0 else { return }
        let step = base * Self.priceStepRatio
        let next = max(0, base + (step * direction))
        let decimals = max(store.activeTicker.priceDecimals, store.tickDecimals(for: step))
        store.orderDraft.priceText = TrimNumberFormatter.formatPrice(next, decimals: decimals)
    }

    private func stepSize(by direction: Double) {
        isSizeFocused = false
        let current = max(0, TrimNumberFormatter.parseGrouped(store.orderDraft.sizeText))
        let next = max(0, current + (Self.sizeStepUSDC * direction))
        store.orderDraft.sizeText = TrimNumberFormatter.format(next, maxDecimals: 2)
    }

    private func stepButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(DesignTokens.textPrimary)
                .frame(width: 22, height: 22)
                .background(DesignTokens.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(DesignTokens.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    /// Links below an input that step 5x as far as its minus and plus buttons.
    private func largeStepLinks(step: @escaping (Double) -> Void) -> some View {
        let multiplier = Self.largeStepMultiplier
        return HStack {
            largeStepLink("−\(Int(multiplier))×") { step(-multiplier) }
            Spacer()
            largeStepLink("+\(Int(multiplier))×") { step(multiplier) }
        }
    }

    private func largeStepLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .underline()
                .tabularNumber()
                .foregroundStyle(DesignTokens.accentTeal)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var priceInputField: some View {
        HStack(spacing: 4) {
            stepButton(systemName: "minus") { stepPrice(by: -1) }
            TextField(store.t(.priceUSDC), text: $store.orderDraft.priceText)
                .keyboardType(.decimalPad)
                .font(.system(size: 13))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .multilineTextAlignment(.center)
                .frame(minWidth: 0, maxWidth: .infinity)
            Button(store.t(.mid)) {
                guard store.orderBook.midPrice > 0 else { return }
                store.orderDraft.priceText = TrimNumberFormatter.formatPrice(store.orderBook.midPrice, decimals: store.activeTicker.priceDecimals)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(DesignTokens.accentTeal)
            stepButton(systemName: "plus") { stepPrice(by: 1) }
        }
        .tradingInputFieldStyle(horizontalPadding: 5, verticalPadding: 4)
    }

    private var sizeInputField: some View {
        HStack(spacing: 4) {
            stepButton(systemName: "minus") { stepSize(by: -1) }
            TextField(store.t(.size), text: $store.orderDraft.sizeText)
                .keyboardType(.decimalPad)
                .focused($isSizeFocused)
                .font(.system(size: 13))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .multilineTextAlignment(.center)
                .frame(minWidth: 0, maxWidth: .infinity)
            Text("USDC")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(DesignTokens.textSecondary)
            stepButton(systemName: "plus") { stepSize(by: 1) }
        }
        .tradingInputFieldStyle(horizontalPadding: 5, verticalPadding: 4)
    }

    private var sizeSliderRow: some View {
        HStack(spacing: 6) {
            Slider(value: sliderBinding, in: 0...100, step: 1)
                .tint(store.orderDraft.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                .disabled(store.maxOrderUSDC <= 0)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0).onChanged { _ in
                        isSizeFocused = false
                    }
                )
            Text("\(Int(sliderPercent))%")
                .font(.system(size: 11))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .frame(width: 32, alignment: .trailing)
        }
    }

    private var orderOptionsSection: some View {
        VStack(spacing: 5) {
            Toggle(store.t(.reduceOnly), isOn: $store.orderDraft.reduceOnly)
                .font(.system(size: 12))
                .foregroundStyle(DesignTokens.textSecondary)
                .tint(DesignTokens.accentTeal)

            HStack {
                Text(store.t(.tif))
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Group {
                    if store.orderDraft.type == .market {
                        Text(TimeInForce.ioc.rawValue)
                    } else {
                        Menu(store.orderDraft.tif.rawValue) {
                            ForEach(TimeInForce.allCases, id: \.self) { item in
                                Button(item.rawValue) { store.orderDraft.tif = item }
                            }
                        }
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.textPrimary)
            }
        }
    }

    private var orderSummarySection: some View {
        let value = max(0, TrimNumberFormatter.parseGrouped(store.orderDraft.sizeText))
        let margin = store.activePosition.map { TrimNumberFormatter.formatUSDC(value / Double(max($0.leverage, 1))) } ?? "—"

        return VStack(spacing: 4) {
            // The exchange computes the liquidation price from leverage and margin that a new order does not know.
            SummaryRow(label: store.t(.liqPrice), value: "—", valueColor: DesignTokens.textTertiary)
            SummaryRow(label: store.t(.orderValue), value: TrimNumberFormatter.formatUSDC(value))
            SummaryRow(label: store.t(.marginRequired), value: margin)
        }
    }

    private func placeOrderButton(_ request: OrderRequest?) -> some View {
        let isEnabled = request != nil && !store.isSubmitting
        return Button {
            guard let request else { return }
            if store.settings.orderConfirm {
                pendingOrder = request
            } else {
                store.submitOrder(request)
            }
        } label: {
            Text(store.t(.placeOrder))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isEnabled ? Color.white : DesignTokens.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    isEnabled
                        ? (store.orderDraft.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        : DesignTokens.disabledCTA
                )
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
        }
        .disabled(!isEnabled)
    }

}

private struct OrderConfirmationPopup: View {
    let order: OrderRequest
    let store: TradingStore
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        let isLong = order.side.isLong
        let accentColor = isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
        let mutedColor = isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted
        let sideLabel = isLong ? store.t(.buyLong) : store.t(.sellShort)
        let typeLabel = order.type == .limit ? store.t(.limitOrder) : store.t(.marketOrder)
        let sizeLabel = "\(TrimNumberFormatter.formatSize(order.size, maxDecimals: 5)) \(order.coin)"
        let priceTitle = order.type == .limit ? store.t(.obPrice) : store.t(.worstPrice)
        let priceLabel = TrimNumberFormatter.formatPrice(order.limitPx, decimals: 6)
        let valueLabel = TrimNumberFormatter.formatIntegerUSDC(order.orderValueUSDC)

        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    Text(store.t(.orderConfirm))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Spacer()
                    Text("\(sideLabel) / \(typeLabel)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(mutedColor)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }

                VStack(spacing: 8) {
                    confirmRow(label: "\(order.coin)-USDC", value: sideLabel, valueColor: accentColor)
                    confirmRow(label: store.t(.quantity), value: sizeLabel)
                    confirmRow(label: priceTitle, value: priceLabel)
                    confirmRow(label: store.t(.orderValue), value: valueLabel)
                    confirmRow(label: store.t(.reduceOnly), value: order.reduceOnly ? "Yes" : "No")
                    confirmRow(label: store.t(.tif), value: order.tif.rawValue)
                    if let network = order.network {
                        confirmRow(label: "Network", value: network.label)
                    }
                }
                .padding(10)
                .background(DesignTokens.surfaceInput)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 10) {
                    Button(action: onCancel) {
                        Text(store.t(.cancel))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(DesignTokens.border, lineWidth: 1)
                            )
                    }

                    Button(action: onConfirm) {
                        Text(store.t(.placeOrder))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(accentColor)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(store.isSubmitting)
                }
            }
            .padding(16)
            .background(DesignTokens.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(accentColor.opacity(0.65), lineWidth: 1.5)
            )
            .padding(.horizontal, 28)
        }
    }

    private func confirmRow(label: String, value: String, valueColor: Color = DesignTokens.textPrimary) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(valueColor)
                .tabularNumber()
        }
    }
}
