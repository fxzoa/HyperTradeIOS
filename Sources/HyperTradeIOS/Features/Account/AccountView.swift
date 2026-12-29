import SwiftUI

struct AccountView: View {
    @Bindable var store: TradingStore
    @State private var showWithdrawSheet = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(store.t(.unifiedAccountSummary))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DesignTokens.textPrimary)

                    metricRow(
                        label: store.t(.unifiedAccountRatio),
                        value: String(format: "%.2f%%", store.account.unifiedAccountRatioPercent),
                        color: DesignTokens.accentTeal
                    )
                    metricRow(
                        label: store.t(.portfolioValue),
                        value: formatUSDC(store.account.portfolioValueUSDC)
                    )
                    metricRow(
                        label: store.t(.unrealizedPnl),
                        value: formatSignedUSDC(store.account.unrealizedPnLUSDC),
                        color: store.account.unrealizedPnLUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                    )
                    metricRow(
                        label: store.t(.maintMargin),
                        value: formatUSDC(store.account.maintMarginUSDC)
                    )
                    metricRow(
                        label: store.t(.unifiedLeverage),
                        value: String(format: "%.2fx", store.account.unifiedLeverage)
                    )
                }
                .padding(14)
                .tradingCardStyle()
                .padding(.horizontal, 12)
                .padding(.top, 12)

                HStack(spacing: 10) {
                    Button {} label: {
                        Text(store.t(.deposit))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DesignTokens.background)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(DesignTokens.accentTeal)
                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
                    }

                    Button {
                        showWithdrawSheet = true
                    } label: {
                        Text(store.t(.withdraw))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(DesignTokens.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
                            .overlay(
                                RoundedRectangle(cornerRadius: DesignTokens.controlRadius)
                                    .stroke(DesignTokens.border, lineWidth: 1)
                            )
                    }
                }
                .padding(.horizontal, 12)
            }
        }
        .sheet(isPresented: $showWithdrawSheet) {
            WithdrawSheet(store: store)
        }
    }

    private func metricRow(label: String, value: String, color: Color = DesignTokens.textPrimary) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .tabularNumber()
                .foregroundStyle(color)
        }
    }

    private func formatUSDC(_ value: Double) -> String {
        String(format: "$%.2f", value)
    }

    private func formatSignedUSDC(_ value: Double) -> String {
        let sign = value >= 0 ? "+" : "-"
        return "\(sign)$\(String(format: "%.2f", abs(value)))"
    }
}
