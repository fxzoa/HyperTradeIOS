import SwiftUI

struct TrailingStopSheet: View {
    @Bindable var store: TradingStore
    let position: Position
    @Environment(\.dismiss) private var dismiss
    @State private var callbackText: String = "1.5"

    /// The position as it is now; `position` is only the copy taken when the sheet opened.
    private var livePosition: Position? { store.positions.first { $0.id == position.id } }
    private var parsedPct: Double { TrimNumberFormatter.parseGrouped(callbackText) }
    private var estTriggerPx: Double {
        let pos = livePosition ?? position
        let refPrice = store.referencePrice(for: pos) ?? 0
        return pos.side.isLong
            ? refPrice * (1.0 - parsedPct / 100.0)
            : refPrice * (1.0 + parsedPct / 100.0)
    }
    private var isValid: Bool { parsedPct > 0 && parsedPct < 50 && livePosition != nil && !store.isSubmitting }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 12) {
                        StepperInputCard(
                            title: store.t(.stopDistance),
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
                                .priceFlash(estTriggerPx, identity: position.id.uuidString)
                                .fontWeight(.semibold)
                                .foregroundStyle(DesignTokens.accentAmber)
                        }
                        .font(.system(size: 14))
                        .tabularNumber()
                    }
                    .padding(12)
                    .tradingCardStyle()

                    if livePosition == nil {
                        Text(store.t(.positionGone))
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.accentCoral)
                    }

                    SheetPrimaryButton(title: store.t(.trailingStop), isEnabled: isValid) {
                        store.placeStopOrder(id: position.id, triggerPx: estTriggerPx, callbackPercent: parsedPct)
                        dismiss()
                    }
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

    private var parsedPrice: Double { TrimNumberFormatter.parseGrouped(priceText) }
    private var parsedSize: Double { TrimNumberFormatter.parseGrouped(sizeText) }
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
                            maxDecimals: 6,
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
                    .font(.system(size: 14))
                    .tabularNumber()
                    .padding(12)
                    .tradingCardStyle()

                    SheetPrimaryButton(title: store.t(.modifyOrder), isEnabled: isValid) {
                        store.modifyOrder(id: order.id, newPrice: parsedPrice, newSize: parsedSize)
                        dismiss()
                    }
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
                priceText = TrimNumberFormatter.formatPrice(order.price, decimals: 6)
                sizeText = TrimNumberFormatter.formatSize(order.size, maxDecimals: 5)
            }
        }
    }
}
