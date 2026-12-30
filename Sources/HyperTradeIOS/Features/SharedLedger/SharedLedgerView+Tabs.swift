import SwiftUI

extension SharedLedgerView {
    private func usdcText(_ value: Double, maxDecimals: Int = 2) -> String {
        "\(TrimNumberFormatter.formatUSDC(value, maxDecimals: maxDecimals, withSymbol: false)) USDC"
    }

    private func toggleExpanded<ID: Hashable>(_ set: inout Set<ID>, id: ID) {
        withAnimation(.easeInOut(duration: 0.16)) {
            if set.contains(id) {
                _ = set.remove(id)
            } else {
                _ = set.insert(id)
            }
        }
    }

    private func collapsedMetric(
        _ title: String,
        _ value: String,
        valueColor: Color = DesignTokens.textPrimary
    ) -> some View {
        metricCell(title, value, valueColor: valueColor)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func collapsibleLedgerCard<Collapsed: View, Expanded: View>(
        isExpanded: Bool,
        onToggle: @escaping () -> Void,
        @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded
    ) -> some View {
        collapsibleLedgerCard(
            isExpanded: isExpanded,
            onToggle: onToggle,
            collapsed: collapsed,
            expanded: expanded,
            footerLeading: { EmptyView() }
        )
    }

    private func collapsibleLedgerCard<Collapsed: View, Expanded: View, Footer: View>(
        isExpanded: Bool,
        onToggle: @escaping () -> Void,
        @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded,
        @ViewBuilder footerLeading: () -> Footer
    ) -> some View {
        VStack(spacing: 8) {
            Button(action: onToggle) {
                if isExpanded {
                    LazyVGrid(
                        columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                        alignment: .leading,
                        spacing: 10
                    ) {
                        expanded()
                    }
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        collapsed()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .padding(.top, 6)
                    }
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider().background(DesignTokens.border)
                HStack(spacing: 12) {
                    footerLeading()
                    Spacer()
                    Button(action: onToggle) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10))
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .tradingCardStyle()
        .padding(.horizontal, 12)
    }

    private func expandAllHeader<ID: Hashable>(
        expanded: Binding<Set<ID>>,
        allIDs: [ID]
    ) -> some View {
        HStack {
            Spacer()
            ledgerExpandToggleButton(isExpandedEmpty: expanded.wrappedValue.isEmpty) {
                if expanded.wrappedValue.isEmpty {
                    expanded.wrappedValue = Set(allIDs)
                } else {
                    expanded.wrappedValue.removeAll()
                }
            }
        }
        .padding(.horizontal, 12)
    }

    private func ledgerExpandToggleButton(isExpandedEmpty: Bool, onToggle: @escaping () -> Void) -> some View {
        Button(isExpandedEmpty ? store.t(.expandAll) : store.t(.collapseAll), action: onToggle)
            .font(.system(size: 11))
            .foregroundStyle(DesignTokens.accentTeal)
    }

    var openOrdersSection: some View {
        VStack(spacing: 4) {
            HStack {
                Text("\(store.t(.filterType)) · \(store.t(.filterSide))")
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Button(store.t(.cancelAll)) { store.cancelAllOrders() }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.accentCoral)
            }
            .padding(.horizontal, 8)

            ForEach(store.openOrders) { order in
                let sideColor = order.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(order.createdAt, includeTime: true)
                let typeText = order.type.rawValue.capitalized
                let priceText = TrimNumberFormatter.formatPriceGrouped(order.price, decimals: 5)
                let sizeText = TrimNumberFormatter.formatSizeGrouped(order.size, maxDecimals: 5)
                let triggerText = order.triggerPrice.map { TrimNumberFormatter.formatPriceGrouped($0, decimals: 5) } ?? "N/A"

                collapsibleLedgerCard(
                    isExpanded: expandedOrders.contains(order.id),
                    onToggle: { toggleExpanded(&expandedOrders, id: order.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), order.baseAsset, valueColor: sideColor)
                        collapsedMetric("Type", typeText)
                        collapsedMetric("Size", sizeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), order.baseAsset, valueColor: sideColor)
                        metricCell("Time", timeText)
                        metricCell("Type", typeText)
                        metricCell("Direction", order.side.isLong ? "Long" : "Short", valueColor: sideColor)
                        metricCell(store.t(.obPrice), priceText)
                        metricCell(store.t(.trigger), triggerText)
                        metricCell("Size", sizeText)
                        metricCell(store.t(.orderValue), usdcText(order.price * order.size))
                        metricCell("Reduce Only", order.reduceOnly ? "Yes" : "No")
                    },
                    footerLeading: {
                        Button(store.t(.modifyOrder)) {
                            modifyOrderTarget = order
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DesignTokens.accentTeal)

                        Button(store.t(.cancel)) {
                            store.cancelOrder(id: order.id)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DesignTokens.accentCoral)
                    }
                )
            }
        }
    }

    var orderHistorySection: some View {
        VStack(spacing: 8) {
            ForEach(store.orderHistory) { item in
                let sideColor = item.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(item.timestamp, includeTime: true)
                let typeText = item.type.rawValue.capitalized
                let triggerText = item.triggerPrice.map { TrimNumberFormatter.formatPriceGrouped($0, decimals: 5) } ?? "N/A"
                let filledText = item.filledSize > 0 ? TrimNumberFormatter.formatSizeGrouped(item.filledSize, maxDecimals: 5) : "--"
                let statusColor: Color = item.status == "Filled" ? DesignTokens.accentTeal : DesignTokens.textPrimary

                collapsibleLedgerCard(
                    isExpanded: expandedHistory.contains(item.id),
                    onToggle: { toggleExpanded(&expandedHistory, id: item.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), item.baseAsset, valueColor: sideColor)
                        collapsedMetric("Time", timeText)
                        collapsedMetric("Type", typeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), item.baseAsset, valueColor: sideColor)
                        metricCell("Time", timeText)
                        metricCell("Type", typeText)
                        metricCell("Direction", item.side.isLong ? "Long" : "Short", valueColor: sideColor)
                        metricCell(store.t(.obPrice), TrimNumberFormatter.formatPriceGrouped(item.price, decimals: 5))
                        metricCell(store.t(.trigger), triggerText)
                        metricCell(store.t(.filledSize), filledText)
                        metricCell("Status", item.status, valueColor: statusColor)
                    }
                )
            }
        }
    }

    var balancesSection: some View {
        VStack(spacing: 8) {
            HStack {
                Toggle(store.t(.hideSmallBalances), isOn: $hideSmallBalances)
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .tint(DesignTokens.accentTeal)
                ledgerExpandToggleButton(isExpandedEmpty: expandedBalances.isEmpty) {
                    if expandedBalances.isEmpty {
                        expandedBalances = Set(store.balances.map(\.asset))
                    } else {
                        expandedBalances.removeAll()
                    }
                }
            }
            .padding(.horizontal, 12)

            ForEach(store.balances.filter { !hideSmallBalances || $0.usdcValue >= 1.0 }) { b in
                let isExpanded = expandedBalances.contains(b.asset)
                VStack(spacing: 8) {
                    Button {
                        toggleExpanded(&expandedBalances, id: b.asset)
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

    var tradeHistorySection: some View {
        VStack(spacing: 8) {
            expandAllHeader(expanded: $expandedFills, allIDs: store.tradeHistory.map(\.id))

            ForEach(store.tradeHistory) { fill in
                let sideColor = fill.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(fill.timestamp, includeTime: true)
                let sizeText = "\(TrimNumberFormatter.formatSizeGrouped(fill.size, maxDecimals: 5)) \(fill.baseAsset)"
                let closedPnLText = fill.closedPnLUSDC.map { usdcText($0) } ?? "--"
                let closedPnLColor: Color = (fill.closedPnLUSDC ?? 0) >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral

                collapsibleLedgerCard(
                    isExpanded: expandedFills.contains(fill.id),
                    onToggle: { toggleExpanded(&expandedFills, id: fill.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), fill.baseAsset, valueColor: sideColor)
                        collapsedMetric("Time", timeText)
                        collapsedMetric("Size", sizeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), fill.baseAsset, valueColor: sideColor)
                        metricCell("Direction", fill.actionLabel, valueColor: sideColor)
                        metricCell(store.t(.obPrice), TrimNumberFormatter.formatPriceGrouped(fill.price, decimals: 5))
                        metricCell("Time", timeText)
                        metricCell("Size", sizeText)
                        metricCell("Trade Value", usdcText(fill.price * fill.size))
                        metricCell(store.t(.closedPnl), closedPnLText, valueColor: fill.closedPnLUSDC == nil ? DesignTokens.textSecondary : closedPnLColor)
                        metricCell(store.t(.fee), usdcText(fill.feeUSDC))
                    }
                )
            }
        }
    }

    var fundingHistorySection: some View {
        VStack(spacing: 8) {
            expandAllHeader(expanded: $expandedFunding, allIDs: store.fundingHistory.map(\.id))

            ForEach(store.fundingHistory) { item in
                let sideColor = item.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let paymentColor = item.paymentUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(item.timestamp, includeTime: true)
                let sizeText = "\(TrimNumberFormatter.formatSizeGrouped(item.positionSize, maxDecimals: 5)) \(item.baseAsset)"
                let paymentText = usdcText(item.paymentUSDC, maxDecimals: 4)
                let rateText = TrimNumberFormatter.formatPercent(item.ratePercent, maxDecimals: 4)

                collapsibleLedgerCard(
                    isExpanded: expandedFunding.contains(item.id),
                    onToggle: { toggleExpanded(&expandedFunding, id: item.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), item.baseAsset, valueColor: sideColor)
                        collapsedMetric("Time", timeText)
                        collapsedMetric("Size", sizeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), item.baseAsset, valueColor: sideColor)
                        metricCell("Time", timeText)
                        metricCell("Size", sizeText)
                        metricCell("Side", item.side.isLong ? "Long" : "Short", valueColor: sideColor)
                        metricCell(store.t(.payment), paymentText, valueColor: paymentColor)
                        metricCell(store.t(.rate), rateText)
                    }
                )
            }
        }
    }
}
