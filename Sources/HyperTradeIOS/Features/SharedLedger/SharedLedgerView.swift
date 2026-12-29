import SwiftUI

enum LedgerTab: Hashable {
    case positions, openOrders, tradeHistory, fundingHistory, orderHistory, balances
}

struct SharedLedgerView: View {
    @Bindable var store: TradingStore
    @State var activeTab: LedgerTab = .positions
    @State var expandedPositions: Set<UUID> = []
    @State var expandedOrders: Set<UUID> = []
    @State var expandedHistory: Set<UUID> = []
    @State var expandedFills: Set<UUID> = []
    @State var expandedFunding: Set<UUID> = []
    @State var expandedBalances: Set<String> = []
    @State var hideSmallBalances: Bool = false
    @State var limitCloseTarget: Position?
    @State var trailingTarget: Position?
    @State var modifyOrderTarget: OpenOrder?
    @State var confirmMarketCloseTarget: Position?
    @State var confirmReverseTarget: Position?

    var body: some View {
        VStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    subTab(.positions, "\(store.t(.ledgerPositions)) (\(store.positions.count))")
                    subTab(.openOrders, "\(store.t(.ledgerOpenOrders)) (\(store.openOrders.count))")
                    subTab(.tradeHistory, store.t(.ledgerTradeHistory))
                    subTab(.fundingHistory, store.t(.ledgerFundingHistory))
                    subTab(.orderHistory, store.t(.ledgerOrderHistory))
                    subTab(.balances, "\(store.t(.ledgerBalances)) (\(store.balances.count))")
                }
                .padding(.horizontal, 8)
            }
            .padding(.top, 2)

            Divider().background(DesignTokens.border)

            switch activeTab {
            case .positions: positionsSection
            case .openOrders: openOrdersSection
            case .balances: balancesSection
            case .tradeHistory: tradeHistorySection
            case .fundingHistory: fundingHistorySection
            case .orderHistory: orderHistorySection
            }
        }
        .sheet(item: $limitCloseTarget) { pos in
            LimitCloseSheet(store: store, position: pos)
        }
        .sheet(item: $trailingTarget) { pos in
            TrailingStopSheet(store: store, position: pos)
        }
        .sheet(item: $modifyOrderTarget) { order in
            ModifyOrderSheet(store: store, order: order)
        }
        .alert(
            store.language == .ja ? "成行決済の確認" : "Confirm Market Close",
            isPresented: Binding(
                get: { confirmMarketCloseTarget != nil },
                set: { if !$0 { confirmMarketCloseTarget = nil } }
            ),
            presenting: confirmMarketCloseTarget
        ) { pos in
            Button(store.t(.cancel), role: .cancel) {
                confirmMarketCloseTarget = nil
            }
            Button(store.t(.marketClose), role: .destructive) {
                store.closePosition(id: pos.id)
                confirmMarketCloseTarget = nil
            }
        } message: { pos in
            let sideText = pos.side.isLong ? "LONG" : "SHORT"
            let val = TrimNumberFormatter.formatIntegerUSDC(pos.positionValueUSDC)
            let pnl = TrimNumberFormatter.formatSignedIntegerUSDC(pos.unrealizedPnL)
            Text(
                store.language == .ja
                    ? "\(pos.baseAsset) \(sideText) (\(TrimNumberFormatter.formatSizeGrouped(pos.size)) \(pos.baseAsset) / \(val)) を成行で全決済します。想定損益: \(pnl)"
                    : "Close \(pos.baseAsset) \(sideText) (\(TrimNumberFormatter.formatSizeGrouped(pos.size)) \(pos.baseAsset) / \(val)) at market. Est. PnL: \(pnl)"
            )
        }
        .alert(
            store.language == .ja ? "ドテン（反転）の確認" : "Confirm Reverse Position",
            isPresented: Binding(
                get: { confirmReverseTarget != nil },
                set: { if !$0 { confirmReverseTarget = nil } }
            ),
            presenting: confirmReverseTarget
        ) { pos in
            Button(store.t(.cancel), role: .cancel) {
                confirmReverseTarget = nil
            }
            Button(store.t(.reversePosition), role: .destructive) {
                store.reversePosition(id: pos.id)
                confirmReverseTarget = nil
            }
        } message: { pos in
            let fromSide = pos.side.isLong ? "LONG" : "SHORT"
            let toSide = pos.side.isLong ? "SHORT" : "LONG"
            let val = TrimNumberFormatter.formatIntegerUSDC(pos.positionValueUSDC)
            Text(
                store.language == .ja
                    ? "\(pos.baseAsset) を \(fromSide) → \(toSide) に同数量 (\(TrimNumberFormatter.formatSizeGrouped(pos.size)) / \(val)) で反転します。"
                    : "Reverse \(pos.baseAsset) from \(fromSide) to \(toSide) with size \(TrimNumberFormatter.formatSizeGrouped(pos.size)) (\(val))."
            )
        }
    }

    private func subTab(_ tab: LedgerTab, _ title: String) -> some View {
        Button {
            activeTab = tab
        } label: {
            VStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 12, weight: activeTab == tab ? .semibold : .regular))
                    .foregroundStyle(activeTab == tab ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                Rectangle()
                    .fill(activeTab == tab ? DesignTokens.accentTeal : .clear)
                    .frame(height: 2)
            }
        }
    }

    func metricCell(_ title: String, _ value: String, valueColor: Color = DesignTokens.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(DesignTokens.textSecondary)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .tabularNumber()
                .foregroundStyle(valueColor)
        }
    }

    private func actionLink(_ title: String, color: Color = DesignTokens.accentTeal, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(color)
        }
    }

    func pillActionButton(_ title: String, fg: Color, bg: Color, border: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(fg)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(bg)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(border, lineWidth: 1))
        }
    }

    func formatSize(_ value: Double) -> String {
        TrimNumberFormatter.formatSizeGrouped(value, maxDecimals: 5)
    }
}
