import SwiftUI

private func autoPriceStep(for price: Double) -> Double {
    if price >= 10_000 { return 10 }
    if price >= 1_000 { return 1 }
    if price >= 100 { return 0.1 }
    if price >= 10 { return 0.01 }
    if price >= 1 { return 0.001 }
    if price >= 0.1 { return 0.0001 }
    return 0.00001
}

private func autoSizeStep(for size: Double) -> Double {
    if size >= 1_000 { return 10 }
    if size >= 100 { return 1 }
    if size >= 10 { return 0.1 }
    if size >= 1 { return 0.01 }
    return 0.001
}

private struct StepperInputCard: View {
    let title: String
    let unit: String
    @Binding var text: String
    let step: Double
    var maxDecimals: Int = 5
    var minValue: Double = 0
    var maxValue: Double? = nil
    var quickActionTitle: String? = nil
    var onQuickAction: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                if let quickActionTitle, let onQuickAction {
                    Button(quickActionTitle, action: onQuickAction)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DesignTokens.accentTeal)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(DesignTokens.accentTealMuted)
                        .clipShape(Capsule())
                }
            }

            HStack(spacing: 8) {
                Button {
                    adjust(by: -step)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DesignTokens.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(DesignTokens.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))
                }
                .buttonStyle(.plain)

                HStack(spacing: 4) {
                    TextField("0", text: $text)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 16, weight: .semibold))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .padding(.horizontal, 8)
                .background(DesignTokens.surfaceInput)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))

                Button {
                    adjust(by: step)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DesignTokens.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(DesignTokens.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func adjust(by delta: Double) {
        let current = Double(text.replacingOccurrences(of: ",", with: "")) ?? 0
        var next = max(minValue, current + delta)
        if let maxValue {
            next = min(maxValue, next)
        }
        text = TrimNumberFormatter.format(next, maxDecimals: maxDecimals)
    }
}

struct LimitCloseSheet: View {
    @Bindable var store: TradingStore
    let position: Position
    @Environment(\.dismiss) private var dismiss
    @State private var priceText: String = ""
    @State private var sizeText: String = ""

    private var parsedPrice: Double { Double(priceText.replacingOccurrences(of: ",", with: "")) ?? 0 }
    private var parsedSize: Double { Double(sizeText.replacingOccurrences(of: ",", with: "")) ?? 0 }
    private var estValue: Double { parsedPrice * parsedSize }
    private var estPnL: Double {
        let diff = position.side.isLong ? (parsedPrice - position.entryPrice) : (position.entryPrice - parsedPrice)
        return diff * parsedSize
    }
    private var isValid: Bool { parsedPrice > 0 && parsedSize > 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Header summary card
                    HStack {
                        HStack(spacing: 6) {
                            Text(position.baseAsset)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(DesignTokens.textPrimary)
                            Text(position.side.isLong ? "LONG" : "SHORT")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(position.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(position.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text("\(position.leverage)x")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(store.t(.markPrice)) \(TrimNumberFormatter.formatPriceGrouped(position.markPrice, decimals: 5))")
                                .font(.system(size: 11))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textSecondary)
                            Text("\(store.t(.quantity)) \(TrimNumberFormatter.formatSizeGrouped(position.size)) \(position.baseAsset)")
                                .font(.system(size: 11))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)
                        }
                    }
                    .padding(12)
                    .tradingCardStyle()

                    // Stepper input cards
                    VStack(spacing: 14) {
                        StepperInputCard(
                            title: store.t(.priceUSDC),
                            unit: "USDC",
                            text: $priceText,
                            step: autoPriceStep(for: position.markPrice),
                            maxDecimals: 5,
                            minValue: 0,
                            quickActionTitle: store.t(.mid)
                        ) {
                            priceText = TrimNumberFormatter.formatPrice(position.markPrice, decimals: 5)
                        }

                        StepperInputCard(
                            title: store.t(.size),
                            unit: position.baseAsset,
                            text: $sizeText,
                            step: autoSizeStep(for: position.size),
                            maxDecimals: 5,
                            minValue: 0,
                            maxValue: position.size,
                            quickActionTitle: "MAX"
                        ) {
                            sizeText = TrimNumberFormatter.formatSize(position.size, maxDecimals: 5)
                        }

                        // Quick percentage selector
                        HStack(spacing: 8) {
                            ForEach([25, 50, 75, 100], id: \.self) { pct in
                                Button {
                                    let val = position.size * (Double(pct) / 100.0)
                                    sizeText = TrimNumberFormatter.formatSize(val, maxDecimals: 5)
                                } label: {
                                    Text("\(pct)%")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(DesignTokens.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(DesignTokens.surfaceInput)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(DesignTokens.border, lineWidth: 1))
                                }
                            }
                        }
                    }
                    .padding(12)
                    .tradingCardStyle()

                    // Estimated outcome card (integers only)
                    VStack(spacing: 8) {
                        HStack {
                            Text(store.t(.orderValue))
                                .foregroundStyle(DesignTokens.textSecondary)
                            Spacer()
                            Text(TrimNumberFormatter.formatIntegerUSDC(estValue))
                                .fontWeight(.semibold)
                                .foregroundStyle(DesignTokens.textPrimary)
                        }
                        HStack {
                            Text(store.language == .ja ? "想定損益" : "Est. PnL")
                                .foregroundStyle(DesignTokens.textSecondary)
                            Spacer()
                            Text(TrimNumberFormatter.formatSignedIntegerUSDC(estPnL))
                                .fontWeight(.bold)
                                .foregroundStyle(estPnL >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        }
                    }
                    .font(.system(size: 13))
                    .tabularNumber()
                    .padding(12)
                    .tradingCardStyle()

                    Button {
                        if isValid {
                            store.limitClosePosition(id: position.id, price: parsedPrice, size: parsedSize)
                            dismiss()
                        }
                    } label: {
                        Text(store.t(.limitClose))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(isValid ? DesignTokens.background : DesignTokens.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(isValid ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(!isValid)
                }
                .padding(14)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(store.t(.limitClose))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t(.cancel)) { dismiss() }
                        .foregroundStyle(DesignTokens.textSecondary)
                }
            }
            .onAppear {
                priceText = TrimNumberFormatter.formatPrice(position.markPrice, decimals: 5)
                sizeText = TrimNumberFormatter.formatSize(position.size, maxDecimals: 5)
            }
        }
    }
}

struct TrailingStopSheet: View {
    @Bindable var store: TradingStore
    let position: Position
    @Environment(\.dismiss) private var dismiss
    @State private var callbackText: String = "1.5"

    private var parsedPct: Double { Double(callbackText) ?? 0 }
    private var estTriggerPx: Double {
        position.side.isLong
            ? position.markPrice * (1.0 - parsedPct / 100.0)
            : position.markPrice * (1.0 + parsedPct / 100.0)
    }
    private var isValid: Bool { parsedPct > 0 && parsedPct < 50 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 12) {
                        StepperInputCard(
                            title: "Callback %",
                            unit: "%",
                            text: $callbackText,
                            step: 0.5,
                            maxDecimals: 2,
                            minValue: 0.1,
                            maxValue: 49.9
                        )

                        HStack {
                            Text(store.t(.trigger))
                                .foregroundStyle(DesignTokens.textSecondary)
                            Spacer()
                            Text(TrimNumberFormatter.formatPriceGrouped(estTriggerPx, decimals: 5))
                                .fontWeight(.semibold)
                                .foregroundStyle(DesignTokens.accentAmber)
                        }
                        .font(.system(size: 13))
                        .tabularNumber()
                    }
                    .padding(12)
                    .tradingCardStyle()

                    Button {
                        if isValid {
                            store.setTrailingStop(id: position.id, callbackPercent: parsedPct)
                            dismiss()
                        }
                    } label: {
                        Text(store.t(.trailingStop))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(isValid ? DesignTokens.background : DesignTokens.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(isValid ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(!isValid)
                }
                .padding(14)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(store.t(.trailingStop))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t(.cancel)) { dismiss() }
                        .foregroundStyle(DesignTokens.textSecondary)
                }
            }
        }
    }
}

struct ModifyOrderSheet: View {
    @Bindable var store: TradingStore
    let order: OpenOrder
    @Environment(\.dismiss) private var dismiss
    @State private var priceText: String = ""
    @State private var sizeText: String = ""

    private var parsedPrice: Double { Double(priceText.replacingOccurrences(of: ",", with: "")) ?? 0 }
    private var parsedSize: Double { Double(sizeText.replacingOccurrences(of: ",", with: "")) ?? 0 }
    private var isValid: Bool { parsedPrice > 0 && parsedSize > 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 14) {
                        StepperInputCard(
                            title: store.t(.priceUSDC),
                            unit: "USDC",
                            text: $priceText,
                            step: autoPriceStep(for: order.price),
                            maxDecimals: 5,
                            minValue: 0
                        )

                        StepperInputCard(
                            title: store.t(.size),
                            unit: order.baseAsset,
                            text: $sizeText,
                            step: autoSizeStep(for: order.size),
                            maxDecimals: 5,
                            minValue: 0
                        )
                    }
                    .padding(12)
                    .tradingCardStyle()

                    HStack {
                        Text(store.t(.orderValue))
                            .foregroundStyle(DesignTokens.textSecondary)
                        Spacer()
                        Text(TrimNumberFormatter.formatIntegerUSDC(parsedPrice * parsedSize))
                            .fontWeight(.semibold)
                            .foregroundStyle(DesignTokens.textPrimary)
                    }
                    .font(.system(size: 13))
                    .tabularNumber()
                    .padding(12)
                    .tradingCardStyle()

                    Button {
                        if isValid {
                            store.modifyOrder(id: order.id, newPrice: parsedPrice, newSize: parsedSize)
                            dismiss()
                        }
                    } label: {
                        Text(store.t(.modifyOrder))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(isValid ? DesignTokens.background : DesignTokens.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(isValid ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(!isValid)
                }
                .padding(14)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(store.t(.modifyOrder))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t(.cancel)) { dismiss() }
                        .foregroundStyle(DesignTokens.textSecondary)
                }
            }
            .onAppear {
                priceText = TrimNumberFormatter.formatPrice(order.price, decimals: 5)
                sizeText = TrimNumberFormatter.formatSize(order.size, maxDecimals: 5)
            }
        }
    }
}
