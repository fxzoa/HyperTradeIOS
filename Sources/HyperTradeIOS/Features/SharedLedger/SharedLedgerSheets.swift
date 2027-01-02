import SwiftUI

struct LimitCloseSheet: View {
    @Bindable var store: TradingStore
    let position: Position
    @Environment(\.dismiss) private var dismiss
    @State private var priceText: String = ""
    @State private var sizeText: String = ""

    /// The position as it is now; `position` is only the copy taken when the sheet opened.
    private var livePosition: Position? { store.positions.first { $0.id == position.id } }
    private var current: Position { livePosition ?? position }
    private var parsedPrice: Double { TrimNumberFormatter.parseGrouped(priceText) }
    private var parsedSize: Double { TrimNumberFormatter.parseGrouped(sizeText) }
    private var estValue: Double { parsedPrice * parsedSize }
    private var estPnL: Double {
        let diff = current.side.isLong ? (parsedPrice - current.entryPrice) : (current.entryPrice - parsedPrice)
        return diff * parsedSize
    }
    private var isValid: Bool { parsedPrice > 0 && parsedSize > 0 && livePosition != nil && !store.isSubmitting }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Header summary card
                    HStack {
                        HStack(spacing: 6) {
                            Text(position.baseAsset)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(DesignTokens.textPrimary)
                            Text(position.side.isLong ? "LONG" : "SHORT")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(position.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(position.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text("\(position.leverage)x")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(store.t(.markPrice)) \(TrimNumberFormatter.formatPriceGrouped(current.markPrice, decimals: 6))")
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textSecondary)
                                .priceFlash(current.markPrice, identity: position.id.uuidString)
                            Text("\(store.t(.quantity)) \(TrimNumberFormatter.formatSizeGrouped(current.size)) \(position.baseAsset)")
                                .font(.system(size: 12))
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
                            maxDecimals: 6,
                            minValue: 0,
                            quickActionTitle: store.t(.mid)
                        ) {
                            priceText = TrimNumberFormatter.formatPrice(current.markPrice, decimals: 6)
                        }

                        StepperInputCard(
                            title: store.t(.size),
                            unit: position.baseAsset,
                            text: $sizeText,
                            step: autoSizeStep(for: position.size),
                            maxDecimals: 5,
                            minValue: 0,
                            maxValue: current.size,
                            quickActionTitle: "MAX"
                        ) {
                            sizeText = TrimNumberFormatter.formatSize(current.size, maxDecimals: 5)
                        }

                        // Quick percentage selector
                        HStack(spacing: 8) {
                            ForEach([25, 50, 75, 100], id: \.self) { pct in
                                Button {
                                    let val = current.size * (Double(pct) / 100.0)
                                    sizeText = TrimNumberFormatter.formatSize(val, maxDecimals: 5)
                                } label: {
                                    Text("\(pct)%")
                                        .font(.system(size: 12, weight: .semibold))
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
                            Text(store.t(.estimatedPnl))
                                .foregroundStyle(DesignTokens.textSecondary)
                            Spacer()
                            Text(TrimNumberFormatter.formatSignedIntegerUSDC(estPnL))
                                .fontWeight(.bold)
                                .foregroundStyle(estPnL >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        }
                    }
                    .font(.system(size: 14))
                    .tabularNumber()
                    .padding(12)
                    .tradingCardStyle()

                    if livePosition == nil {
                        Text(store.t(.positionGone))
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.accentCoral)
                    }

                    SheetPrimaryButton(title: store.t(.limitClose), isEnabled: isValid) {
                        store.limitClosePosition(id: position.id, price: parsedPrice, size: parsedSize)
                        dismiss()
                    }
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
                priceText = TrimNumberFormatter.formatPrice(current.markPrice, decimals: 6)
                sizeText = TrimNumberFormatter.formatSize(current.size, maxDecimals: 5)
            }
        }
    }
}
