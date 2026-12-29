import SwiftUI

enum LedgerTab: Hashable {
    case balances, positions, openOrders, twap, tradeHistory, fundingHistory, orderHistory
}

struct SharedLedgerView: View {
    @Bindable var store: TradingStore
    @State private var activeTab: LedgerTab = .positions
    @State private var expandedPositions: Set<UUID> = []
    @State private var expandedOrders: Set<UUID> = []
    @State private var expandedHistory: Set<UUID> = []
    @State private var expandedFills: Set<UUID> = []
    @State private var expandedFunding: Set<UUID> = []
    @State private var expandedBalances: Set<String> = []
    @State private var hideSmallBalances: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    subTab(.balances, "\(store.t(.ledgerBalances)) (\(store.balances.count))")
                    subTab(.positions, "\(store.t(.ledgerPositions)) (\(store.positions.count))")
                    subTab(.openOrders, "\(store.t(.ledgerOpenOrders)) (\(store.openOrders.count))")
                    subTab(.twap, store.t(.ledgerTwap))
                    subTab(.tradeHistory, store.t(.ledgerTradeHistory))
                    subTab(.fundingHistory, store.t(.ledgerFundingHistory))
                    subTab(.orderHistory, store.t(.ledgerOrderHistory))
                }
                .padding(.horizontal, 12)
            }
            .padding(.top, 6)

            Divider().background(DesignTokens.border)

            switch activeTab {
            case .positions: positionsSection
            case .openOrders: openOrdersSection
            case .balances: balancesSection
            case .tradeHistory: tradeHistorySection
            case .fundingHistory: fundingHistorySection
            case .orderHistory: orderHistorySection
            case .twap:
                Text("—")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .padding(.vertical, 24)
            }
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

    private var positionsSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text(store.t(.filterMarket))
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Button(store.t(.expandAll)) {
                    expandedPositions = Set(store.positions.map(\.id))
                }
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.accentTeal)
                Button(store.t(.collapseAll)) {
                    expandedPositions.removeAll()
                }
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
            }
            .padding(.horizontal, 12)

            ForEach(store.positions) { pos in
                let isExpanded = expandedPositions.contains(pos.id)
                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedPositions.remove(pos.id) } else { expandedPositions.insert(pos.id) }
                    } label: {
                        HStack {
                            Text("\(pos.baseAsset) \(pos.leverage)x")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(pos.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            Spacer()
                            Text("\(formatSize(pos.size)) \(pos.baseAsset)")
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)
                            Spacer()
                            let pnlColor = pos.unrealizedPnL >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                            let sign = pos.unrealizedPnL >= 0 ? "+" : ""
                            Text("\(sign)$\(String(format: "%.2f", pos.unrealizedPnL)) (\(sign)\(String(format: "%.1f", pos.roePercent))%)")
                                .font(.system(size: 12, weight: .medium))
                                .tabularNumber()
                                .foregroundStyle(pnlColor)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                    }

                    if isExpanded {
                        Divider().background(DesignTokens.border)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                            metricCell(store.t(.entryPrice), String(format: "%.5f", pos.entryPrice))
                            metricCell(store.t(.markPrice), String(format: "%.5f", pos.markPrice))
                            metricCell(store.t(.liqPrice), String(format: "%.5f", pos.liquidationPrice), valueColor: DesignTokens.accentCoral)
                            metricCell(store.t(.positionValue), String(format: "%.2f USDC", pos.positionValueUSDC))
                            metricCell(store.t(.margin), String(format: "$%.2f", pos.marginUSDC))
                            metricCell(store.t(.funding), String(format: "$%.2f", pos.fundingPaidUSDC), valueColor: pos.fundingPaidUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        }
                        HStack(spacing: 12) {
                            actionLink(store.t(.limitClose)) {}
                            actionLink(store.t(.marketClose)) { store.closePosition(id: pos.id) }
                            actionLink(store.t(.trailingStop)) {}
                            actionLink(store.t(.reversePosition)) {}
                        }
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    private var openOrdersSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(store.t(.filterType)) · \(store.t(.filterSide))")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Button(store.t(.cancelAll)) { store.cancelAllOrders() }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DesignTokens.accentCoral)
            }
            .padding(.horizontal, 12)

            ForEach(store.openOrders) { order in
                let isExpanded = expandedOrders.contains(order.id)
                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedOrders.remove(order.id) } else { expandedOrders.insert(order.id) }
                    } label: {
                        HStack {
                            Text("\(order.baseAsset) \(order.type.rawValue.capitalized)")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(order.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            Spacer()
                            Text(String(format: "%.2f", order.price))
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)
                            Spacer()
                            Text(String(format: "%.4f", order.size))
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textSecondary)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                    }
                    if isExpanded {
                        Divider().background(DesignTokens.border)
                        HStack {
                            metricCell(store.t(.trigger), order.triggerPrice.map { String(format: "%.2f", $0) } ?? "N/A")
                            Spacer()
                            actionLink(store.t(.modifyOrder)) {}
                            actionLink(store.t(.cancel), color: DesignTokens.accentCoral) { store.cancelOrder(id: order.id) }
                        }
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    private var orderHistorySection: some View {
        VStack(spacing: 8) {
            ForEach(store.orderHistory) { item in
                let isExpanded = expandedHistory.contains(item.id)
                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedHistory.remove(item.id) } else { expandedHistory.insert(item.id) }
                    } label: {
                        HStack {
                            Text(item.baseAsset)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(item.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            Spacer()
                            Text(item.type.rawValue.capitalized)
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.textSecondary)
                            Spacer()
                            Text(item.status)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(item.status == "Filled" ? DesignTokens.accentTeal : DesignTokens.textSecondary)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                    }
                    if isExpanded {
                        Divider().background(DesignTokens.border)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                            metricCell(store.t(.obPrice), String(format: "%.5f", item.price))
                            metricCell(store.t(.filledSize), formatSize(item.filledSize))
                            metricCell(store.t(.trigger), item.triggerPrice.map { String(format: "%.2f", $0) } ?? "N/A")
                        }
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    private var balancesSection: some View {
        VStack(spacing: 8) {
            HStack {
                Toggle(store.t(.hideSmallBalances), isOn: $hideSmallBalances)
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .tint(DesignTokens.accentTeal)
                Button(expandedBalances.isEmpty ? store.t(.expandAll) : store.t(.collapseAll)) {
                    if expandedBalances.isEmpty {
                        expandedBalances = Set(store.balances.map(\.asset))
                    } else {
                        expandedBalances.removeAll()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.accentTeal)
            }
            .padding(.horizontal, 12)

            ForEach(store.balances.filter { !hideSmallBalances || $0.usdcValue >= 1.0 }) { b in
                let isExpanded = expandedBalances.contains(b.asset)
                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedBalances.remove(b.asset) } else { expandedBalances.insert(b.asset) }
                    } label: {
                        HStack {
                            Text(b.asset)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DesignTokens.textPrimary)
                            Spacer()
                            Text(String(format: "$%.2f", b.usdcValue))
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)
                            Spacer()
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                    }
                    if isExpanded {
                        Divider().background(DesignTokens.border)
                        HStack {
                            metricCell(store.t(.quantity), String(format: "%.4f %@", b.total, b.asset))
                            Spacer()
                            metricCell("USDC", String(format: "$%.2f", b.usdcValue))
                        }
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    private var tradeHistorySection: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                Button(expandedFills.isEmpty ? store.t(.expandAll) : store.t(.collapseAll)) {
                    if expandedFills.isEmpty {
                        expandedFills = Set(store.tradeHistory.map(\.id))
                    } else {
                        expandedFills.removeAll()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.accentTeal)
            }
            .padding(.horizontal, 12)

            ForEach(store.tradeHistory) { fill in
                let isExpanded = expandedFills.contains(fill.id)
                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedFills.remove(fill.id) } else { expandedFills.insert(fill.id) }
                    } label: {
                        HStack {
                            Text("\(fill.baseAsset) \(fill.actionLabel)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(fill.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            Spacer()
                            Text(String(format: "%.5f", fill.price))
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                    }
                    if isExpanded {
                        Divider().background(DesignTokens.border)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                            metricCell(store.t(.quantity), formatSize(fill.size))
                            metricCell(store.t(.fee), String(format: "$%.2f", fill.feeUSDC))
                            metricCell(store.t(.closedPnl), fill.closedPnLUSDC.map { String(format: "$%.2f", $0) } ?? "--", valueColor: (fill.closedPnLUSDC ?? 0) >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        }
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    private var fundingHistorySection: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                Button(expandedFunding.isEmpty ? store.t(.expandAll) : store.t(.collapseAll)) {
                    if expandedFunding.isEmpty {
                        expandedFunding = Set(store.fundingHistory.map(\.id))
                    } else {
                        expandedFunding.removeAll()
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.accentTeal)
            }
            .padding(.horizontal, 12)

            ForEach(store.fundingHistory) { item in
                let isExpanded = expandedFunding.contains(item.id)
                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedFunding.remove(item.id) } else { expandedFunding.insert(item.id) }
                    } label: {
                        HStack {
                            Text("\(item.baseAsset) \(item.side.isLong ? "Long" : "Short")")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(item.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            Spacer()
                            Text(String(format: "%.4f USDC", item.paymentUSDC))
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(item.paymentUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                    }
                    if isExpanded {
                        Divider().background(DesignTokens.border)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                            metricCell(store.t(.rate), String(format: "%.4f%%", item.ratePercent), valueColor: item.ratePercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            metricCell(store.t(.quantity), formatSize(item.positionSize))
                            metricCell(store.t(.payment), String(format: "%.4f", item.paymentUSDC), valueColor: item.paymentUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        }
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    private func metricCell(_ title: String, _ value: String, valueColor: Color = DesignTokens.textPrimary) -> some View {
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

    private func formatSize(_ value: Double) -> String {
        value >= 100 ? String(format: "%.0f", value) : String(format: "%.5f", value)
    }
}
