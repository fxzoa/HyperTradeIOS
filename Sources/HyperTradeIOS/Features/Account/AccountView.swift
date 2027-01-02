import SwiftUI

struct AccountView: View {
    @Bindable var store: TradingStore
    @State private var showWithdrawSheet = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(store.t(.unifiedAccountSummary))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(DesignTokens.textPrimary)

                    SummaryRow(
                        label: store.t(.unifiedAccountRatio),
                        value: TrimNumberFormatter.formatPercent(store.account.unifiedAccountRatioPercent, maxDecimals: 0),
                        valueColor: DesignTokens.accentTeal,
                        fontSize: 14,
                        valueFontSize: 15,
                        valueWeight: .semibold
                    )
                    SummaryRow(
                        label: store.t(.portfolioValue),
                        value: TrimNumberFormatter.formatIntegerUSDC(store.account.portfolioValueUSDC),
                        fontSize: 14,
                        valueFontSize: 15,
                        valueWeight: .semibold
                    )
                    SummaryRow(
                        label: store.t(.unrealizedPnl),
                        value: TrimNumberFormatter.formatSignedIntegerUSDC(store.account.unrealizedPnLUSDC),
                        valueColor: store.account.unrealizedPnLUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral,
                        fontSize: 14,
                        valueFontSize: 15,
                        valueWeight: .semibold
                    )
                    SummaryRow(
                        label: store.t(.maintMargin),
                        value: TrimNumberFormatter.formatIntegerUSDC(store.account.maintMarginUSDC),
                        fontSize: 14,
                        valueFontSize: 15,
                        valueWeight: .semibold
                    )
                    SummaryRow(
                        label: store.t(.unifiedLeverage),
                        value: "\(TrimNumberFormatter.format(store.account.unifiedLeverage, maxDecimals: 0))x",
                        fontSize: 14,
                        valueFontSize: 15,
                        valueWeight: .semibold
                    )
                }
                .padding(14)
                .tradingCardStyle()
                .padding(.horizontal, 12)
                .padding(.top, 12)

                HStack(spacing: 10) {
                    Button {} label: {
                        Text(store.t(.deposit))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.background)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(DesignTokens.accentTeal)
                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
                    }
                    .disabled(true)
                    .opacity(0.4)

                    Button {
                        showWithdrawSheet = true
                    } label: {
                        Text(store.t(.withdraw))
                            .font(.system(size: 15, weight: .semibold))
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
                    .disabled(true)
                    .opacity(0.4)
                }
                .padding(.horizontal, 12)

                Text(store.t(.transfersUnsupported))
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .padding(.horizontal, 12)
            }
        }
        .sheet(isPresented: $showWithdrawSheet) {
            WithdrawSheet(store: store)
        }
    }
}
