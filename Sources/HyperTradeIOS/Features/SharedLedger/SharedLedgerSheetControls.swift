import SwiftUI

func autoPriceStep(for price: Double) -> Double {
    if price >= 10_000 { return 10 }
    if price >= 1_000 { return 1 }
    if price >= 100 { return 0.1 }
    if price >= 10 { return 0.01 }
    if price >= 1 { return 0.001 }
    if price >= 0.1 { return 0.0001 }
    return 0.00001
}

func autoSizeStep(for size: Double) -> Double {
    if size >= 1_000 { return 10 }
    if size >= 100 { return 1 }
    if size >= 10 { return 0.1 }
    if size >= 1 { return 0.01 }
    return 0.001
}

struct StepperInputCard: View {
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
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                if let quickActionTitle, let onQuickAction {
                    Button(quickActionTitle, action: onQuickAction)
                        .font(.system(size: 12, weight: .semibold))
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
                        .font(.system(size: 15, weight: .bold))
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
                        .font(.system(size: 17, weight: .semibold))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(.system(size: 12, weight: .medium))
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
                        .font(.system(size: 15, weight: .bold))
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
        let current = TrimNumberFormatter.parseGrouped(text)
        var next = max(minValue, current + delta)
        if let maxValue {
            next = min(maxValue, next)
        }
        text = TrimNumberFormatter.format(next, maxDecimals: maxDecimals)
    }
}

struct SheetPrimaryButton: View {
    let title: String
    let isEnabled: Bool
    var tint: Color = DesignTokens.accentTeal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(isEnabled ? DesignTokens.background : DesignTokens.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(isEnabled ? tint : DesignTokens.disabledCTA)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .disabled(!isEnabled)
    }
}
