import SwiftUI

enum LedgerTab: Hashable {
    case balances, positions, openOrders, tradeHistory, fundingHistory, orderHistory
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
    @State private var limitCloseTarget: Position?
    @State private var trailingTarget: Position?
    @State private var modifyOrderTarget: OpenOrder?

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    subTab(.balances, "\(store.t(.ledgerBalances)) (\(store.balances.count))")
                    subTab(.positions, "\(store.t(.ledgerPositions)) (\(store.positions.count))")
                    subTab(.openOrders, "\(store.t(.ledgerOpenOrders)) (\(store.openOrders.count))")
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
                            Text("\(TrimNumberFormatter.formatSignedUSDC(pos.unrealizedPnL)) (\(TrimNumberFormatter.formatPercent(pos.roePercent, maxDecimals: 1, signed: true)))")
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
                            metricCell(store.t(.entryPrice), TrimNumberFormatter.formatPrice(pos.entryPrice, decimals: 5))
                            metricCell(store.t(.markPrice), TrimNumberFormatter.formatPrice(pos.markPrice, decimals: 5))
                            metricCell(store.t(.liqPrice), TrimNumberFormatter.formatPrice(pos.liquidationPrice, decimals: 5), valueColor: DesignTokens.accentCoral)
                            metricCell(store.t(.positionValue), "\(TrimNumberFormatter.formatUSDC(pos.positionValueUSDC, withSymbol: false)) USDC")
                            metricCell(store.t(.margin), TrimNumberFormatter.formatUSDC(pos.marginUSDC))
                            metricCell(store.t(.funding), TrimNumberFormatter.formatUSDC(pos.fundingPaidUSDC), valueColor: pos.fundingPaidUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        }
                        HStack(spacing: 12) {
                            actionLink(store.t(.limitClose)) { limitCloseTarget = pos }
                            actionLink(store.t(.marketClose)) { store.closePosition(id: pos.id) }
                            actionLink(store.t(.trailingStop)) { trailingTarget = pos }
                            actionLink(store.t(.reversePosition), color: DesignTokens.accentAmber) { store.reversePosition(id: pos.id) }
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
                            Text(TrimNumberFormatter.formatPrice(order.price, decimals: 5))
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)
                            Spacer()
                            Text(TrimNumberFormatter.formatSize(order.size, maxDecimals: 5))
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
                            metricCell(store.t(.trigger), order.triggerPrice.map { TrimNumberFormatter.formatPrice($0, decimals: 5) } ?? "N/A")
                            Spacer()
                            actionLink(store.t(.modifyOrder)) { modifyOrderTarget = order }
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
                            metricCell(store.t(.obPrice), TrimNumberFormatter.formatPrice(item.price, decimals: 5))
                            metricCell(store.t(.filledSize), formatSize(item.filledSize))
                            metricCell(store.t(.trigger), item.triggerPrice.map { TrimNumberFormatter.formatPrice($0, decimals: 5) } ?? "N/A")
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
                            Text(TrimNumberFormatter.formatUSDC(b.usdcValue))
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
                            metricCell(store.t(.quantity), "\(TrimNumberFormatter.formatSize(b.total, maxDecimals: 5)) \(b.asset)")
                            Spacer()
                            metricCell("USDC", TrimNumberFormatter.formatUSDC(b.usdcValue))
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
                            Text(TrimNumberFormatter.formatPrice(fill.price, decimals: 5))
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
                            metricCell(store.t(.fee), TrimNumberFormatter.formatUSDC(fill.feeUSDC))
                            metricCell(store.t(.closedPnl), fill.closedPnLUSDC.map { TrimNumberFormatter.formatUSDC($0) } ?? "--", valueColor: (fill.closedPnLUSDC ?? 0) >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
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
                            Text("\(TrimNumberFormatter.formatUSDC(item.paymentUSDC, maxDecimals: 4, withSymbol: false)) USDC")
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
                            metricCell(store.t(.rate), TrimNumberFormatter.formatPercent(item.ratePercent, maxDecimals: 4), valueColor: item.ratePercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                            metricCell(store.t(.quantity), formatSize(item.positionSize))
                            metricCell(store.t(.payment), TrimNumberFormatter.formatUSDC(item.paymentUSDC, maxDecimals: 4, withSymbol: false), valueColor: item.paymentUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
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
        TrimNumberFormatter.formatSize(value, maxDecimals: 5)
    }
}

private struct LimitCloseSheet: View {
    @Bindable var store: TradingStore
    let position: Position
    @Environment(\.dismiss) private var dismiss
    @State private var priceText: String = ""
    @State private var sizeText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("\(position.baseAsset) \(position.side.isLong ? "Long" : "Short")") {
                    TextField(store.t(.priceUSDC), text: $priceText)
                        .keyboardType(.decimalPad)
                    TextField(store.t(.size), text: $sizeText)
                        .keyboardType(.decimalPad)
                }
                Section {
                    Button(store.t(.limitClose)) {
                        if let px = Double(priceText), let sz = Double(sizeText), px > 0, sz > 0 {
                            store.limitClosePosition(id: position.id, price: px, size: sz)
                            dismiss()
                        }
                    }
                    .foregroundStyle(DesignTokens.accentTeal)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DesignTokens.background)
            .navigationTitle(store.t(.limitClose))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t(.cancel)) { dismiss() }
                }
            }
            .onAppear {
                priceText = TrimNumberFormatter.formatPrice(position.markPrice, decimals: 5)
                sizeText = TrimNumberFormatter.formatSize(position.size, maxDecimals: 5)
            }
        }
    }
}

private struct TrailingStopSheet: View {
    @Bindable var store: TradingStore
    let position: Position
    @Environment(\.dismiss) private var dismiss
    @State private var callbackText: String = "1.5"

    var body: some View {
        NavigationStack {
            Form {
                Section("\(position.baseAsset) \(store.t(.trailingStop))") {
                    HStack {
                        Text("Callback %")
                        Spacer()
                        TextField("1.5", text: $callbackText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section {
                    Button(store.t(.trailingStop)) {
                        if let pct = Double(callbackText), pct > 0, pct < 50 {
                            store.setTrailingStop(id: position.id, callbackPercent: pct)
                            dismiss()
                        }
                    }
                    .foregroundStyle(DesignTokens.accentTeal)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DesignTokens.background)
            .navigationTitle(store.t(.trailingStop))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t(.cancel)) { dismiss() }
                }
            }
        }
    }
}

private struct ModifyOrderSheet: View {
    @Bindable var store: TradingStore
    let order: OpenOrder
    @Environment(\.dismiss) private var dismiss
    @State private var priceText: String = ""
    @State private var sizeText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("\(order.baseAsset) \(order.type.rawValue.capitalized)") {
                    TextField(store.t(.priceUSDC), text: $priceText)
                        .keyboardType(.decimalPad)
                    TextField(store.t(.size), text: $sizeText)
                        .keyboardType(.decimalPad)
                }
                Section {
                    Button(store.t(.modifyOrder)) {
                        if let px = Double(priceText), let sz = Double(sizeText), px > 0, sz > 0 {
                            store.modifyOrder(id: order.id, newPrice: px, newSize: sz)
                            dismiss()
                        }
                    }
                    .foregroundStyle(DesignTokens.accentTeal)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DesignTokens.background)
            .navigationTitle(store.t(.modifyOrder))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t(.cancel)) { dismiss() }
                }
            }
            .onAppear {
                priceText = TrimNumberFormatter.formatPrice(order.price, decimals: 5)
                sizeText = TrimNumberFormatter.formatSize(order.size, maxDecimals: 5)
            }
        }
    }
}
