import SwiftUI

enum DesignTokens {
    // Deep teal-charcoal surfaces matching /mnt/d/pic
    static let background = Color(hex: 0x0B1215)
    static let surfaceElevated = Color(hex: 0x131F23)
    static let surfaceInput = Color(hex: 0x18262B)
    static let border = Color(hex: 0x23353A)

    // Semantic accents
    static let accentTeal = Color(hex: 0x50E3C2)       // Long / Buy / Profit / Active tab
    static let accentTealMuted = Color(hex: 0x1C3A36)  // Disabled Buy CTA / Bid depth bar
    static let accentCoral = Color(hex: 0xF06277)      // Short / Sell / Loss
    static let accentCoralMuted = Color(hex: 0x3A1E26) // Disabled Sell CTA / Ask depth bar
    static let accentPurple = Color(hex: 0x9C7CF4)     // Axis highlight

    // Typography hierarchy
    static let textPrimary = Color(hex: 0xF2F6F6)
    static let textSecondary = Color(hex: 0x7F9094)
    static let textTertiary = Color(hex: 0x55666B)

    // Radii & spacing
    static let cardRadius: CGFloat = 10
    static let controlRadius: CGFloat = 6
    static let compactPadding: CGFloat = 10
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
}
