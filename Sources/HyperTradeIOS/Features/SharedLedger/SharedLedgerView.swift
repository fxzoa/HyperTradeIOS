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
    @State var cancelRequest: CancelRequest?
    @State var tradeTypeFilter: String = "All"
    @State var tradeSideFilter: String = "All"
    @State var tradeRoleFilter: String = "All"
    @State var tradeMarketFilter: String = "All"

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    subTab(.positions, "\(store.t(.ledgerPositions)) (\(store.positions.count))")
                    subTab(.openOrders, "\(store.t(.ledgerOpenOrders)) (\(store.openOrders.count))")
                    subTab(.tradeHistory, store.t(.ledgerTradeHistory))
                    subTab(.fundingHistory, store.t(.ledgerFundingHistory))
                    subTab(.balances, "\(store.t(.ledgerBalances)) (\(store.balances.count))")
                }
                .padding(.horizontal, 8)
            }
            .padding(.top, 0)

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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(item: $limitCloseTarget) { pos in
            LimitCloseSheet(store: store, position: pos)
        }
        .sheet(item: $trailingTarget) { pos in
            TrailingStopSheet(store: store, position: pos)
        }
        .sheet(item: $modifyOrderTarget) { order in
            ModifyOrderSheet(store: store, order: order)
        }
        .sheet(item: $cancelRequest) { request in
            CancelOrderSheet(store: store, request: request)
        }
        .alert(
            store.t(.confirmMarketCloseTitle),
            isPresented: isPresentedBinding($confirmMarketCloseTarget),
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
                String(
                    format: store.t(.confirmMarketCloseBody),
                    pos.baseAsset,
                    sideText,
                    TrimNumberFormatter.formatSizeGrouped(pos.size),
                    pos.baseAsset,
                    val,
                    pnl
                )
            )
        }
        .alert(
            store.t(.confirmReverseTitle),
            isPresented: isPresentedBinding($confirmReverseTarget),
            presenting: confirmReverseTarget
        ) { pos in
            Button(store.t(.cancel), role: .cancel) {
                confirmReverseTarget = nil
            }
            Button(store.t(.reversePosition), role: .destructive) {
                store.reversePosition(id: pos.id, confirmedSize: pos.size)
                confirmReverseTarget = nil
            }
        } message: { pos in
            let fromSide = pos.side.isLong ? "LONG" : "SHORT"
            let toSide = pos.side.isLong ? "SHORT" : "LONG"
            let val = TrimNumberFormatter.formatIntegerUSDC(pos.positionValueUSDC)
            Text(
                String(
                    format: store.t(.confirmReverseBody),
                    pos.baseAsset,
                    fromSide,
                    toSide,
                    TrimNumberFormatter.formatSizeGrouped(pos.size),
                    val
                )
            )
        }
    }

    /// Shows the confirmation, or cancels right away when it is switched off in the settings.
    func requestCancel(_ request: CancelRequest) {
        guard !store.settings.cancelConfirm else {
            cancelRequest = request
            return
        }
        switch request {
        case .order(let id): store.cancelOrder(id: id)
        case .all: store.cancelAllOrders()
        }
    }

    private func isPresentedBinding<T>(_ target: Binding<T?>) -> Binding<Bool> {
        Binding(
            get: { target.wrappedValue != nil },
            set: { if !$0 { target.wrappedValue = nil } }
        )
    }

    private func subTab(_ tab: LedgerTab, _ title: String) -> some View {
        Button {
            activeTab = tab
        } label: {
            VStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13, weight: activeTab == tab ? .semibold : .regular))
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
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .tabularNumber()
                .foregroundStyle(valueColor)
        }
    }

    struct PillButtonStyle {
        let fg: Color
        let bg: Color
        let border: Color

        static let neutral = PillButtonStyle(fg: DesignTokens.textPrimary, bg: DesignTokens.surfaceInput, border: DesignTokens.border)
        static let teal = PillButtonStyle(fg: DesignTokens.accentTeal, bg: DesignTokens.accentTealMuted, border: DesignTokens.accentTeal.opacity(0.4))
        static let coral = PillButtonStyle(fg: DesignTokens.accentCoral, bg: DesignTokens.accentCoralMuted, border: DesignTokens.accentCoral.opacity(0.45))
        static let amber = PillButtonStyle(fg: DesignTokens.accentAmber, bg: DesignTokens.accentAmber.opacity(0.14), border: DesignTokens.accentAmber.opacity(0.45))
    }

    func pillActionButton(_ title: String, style: PillButtonStyle, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(style.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(style.bg)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(style.border, lineWidth: 1))
        }
    }
}
