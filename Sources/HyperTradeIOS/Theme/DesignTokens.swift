import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum DesignTokens {
    // Dynamic Light / Dark surfaces matching /mnt/d/pic (Dark) & /mnt/d/pic/add1 (Light)
    static let background = dynamic(light: 0xFFFFFF, dark: 0x0B1215)
    static let surfaceElevated = dynamic(light: 0xF4F5F7, dark: 0x131F23)
    static let surfaceInput = dynamic(light: 0xEFF1F4, dark: 0x18262B)
    static let border = dynamic(light: 0xE5E7EB, dark: 0x23353A)

    // Semantic accents
    static let accentTeal = dynamic(light: 0x0D9488, dark: 0x50E3C2)
    static let accentTealMuted = dynamic(light: 0xD1FAE5, dark: 0x1C3A36)
    static let accentCoral = dynamic(light: 0xEF4444, dark: 0xF06277)
    static let accentCoralMuted = dynamic(light: 0xFEE2E2, dark: 0x3A1E26)
    static let accentBlue = dynamic(light: 0x2563EB, dark: 0x60A5FA)
    static let accentAmber = Color(hex: 0xF59E0B)
    static let accentYellow = dynamic(light: 0xCA8A04, dark: 0xFACC15)
    static let accentPurple = dynamic(light: 0x7C3AED, dark: 0xA78BFA)
    static let disabledCTA = dynamic(light: 0xB2CEC9, dark: 0x1C3A36)
    static let priceFlashUp = Color(hex: 0xEF4444, alpha: 0.28)
    static let priceFlashDown = Color(hex: 0x3B82F6, alpha: 0.28)

    // Typography hierarchy
    static let textPrimary = dynamic(light: 0x111827, dark: 0xF2F6F6)
    static let textSecondary = dynamic(light: 0x4B5563, dark: 0x8F9FA3)
    static let textTertiary = dynamic(light: 0x6B7280, dark: 0x7A8B90)

    // Radii & spacing
    static let cardRadius: CGFloat = 10
    static let controlRadius: CGFloat = 6
    static let compactPadding: CGFloat = 10

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1.0
            )
        })
        #else
        return Color(hex: dark)
        #endif
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

struct TabularNumberModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.monospacedDigit()
    }
}

extension View {
    func tabularNumber() -> some View {
        modifier(TabularNumberModifier())
    }

    func tradingCardStyle() -> some View {
        self
            .background(DesignTokens.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.cardRadius)
                    .stroke(DesignTokens.border, lineWidth: 1)
            )
    }

    func tradingInputFieldStyle(
        horizontalPadding: CGFloat = 8,
        verticalPadding: CGFloat = 6,
        cornerRadius: CGFloat = DesignTokens.controlRadius
    ) -> some View {
        self
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(DesignTokens.border, lineWidth: 1)
            )
    }
}

struct SummaryRow: View {
    let label: String
    let value: String
    var valueColor: Color = DesignTokens.textPrimary
    var fontSize: CGFloat = 11
    var valueFontSize: CGFloat? = nil
    var valueWeight: Font.Weight = .medium

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: fontSize))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: valueFontSize ?? fontSize, weight: valueWeight))
                .tabularNumber()
                .foregroundStyle(valueColor)
        }
    }
}
