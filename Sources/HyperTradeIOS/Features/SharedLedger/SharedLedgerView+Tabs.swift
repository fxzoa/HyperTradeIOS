import SwiftUI

extension SharedLedgerView {
    var openOrdersSection: some View {
        VStack(spacing: 1) {
            HStack {
                Text("\(store.t(.filterType)) · \(store.t(.filterSide))")
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Button(store.t(.cancelAll)) { store.cancelAllOrders() }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.accentCoral)
            }
            .padding(.horizontal, LedgerLayout.cardHorizontalPadding + 2)

            ForEach(store.openOrders) { order in
                let color = sideColor(isLong: order.side.isLong)
                let timeText = ledgerTimeText(order.createdAt)
                let typeText = order.type.rawValue.capitalized
                let priceText = TrimNumberFormatter.formatPriceGrouped(order.price, decimals: 5)
                let sizeText = TrimNumberFormatter.formatSizeGrouped(order.size, maxDecimals: 5)
                let triggerText = order.triggerPrice.map { TrimNumberFormatter.formatPriceGrouped($0, decimals: 5) } ?? "N/A"

                collapsibleLedgerCard(
                    isExpanded: expandedOrders.contains(order.id),
                    onToggle: { toggleExpanded(&expandedOrders, id: order.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), order.baseAsset, valueColor: color)
                        collapsedMetric(store.t(.filterType), typeText)
                        collapsedMetric(store.t(.quantity), sizeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), order.baseAsset, valueColor: color)
                        metricCell(store.t(.time), timeText)
                        metricCell(store.t(.filterType), typeText)
                        metricCell(store.t(.direction), order.side.isLong ? "Long" : "Short", valueColor: color)
                        metricCell(store.t(.obPrice), priceText)
                        metricCell(store.t(.trigger), triggerText)
                        metricCell(store.t(.quantity), sizeText)
                        metricCell(store.t(.orderValue), usdcText(order.price * order.size))
                        metricCell(store.t(.reduceOnly), order.reduceOnly ? "Yes" : "No")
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
        VStack(spacing: 1) {
            ForEach(store.orderHistory) { item in
                let color = sideColor(isLong: item.side.isLong)
                let timeText = ledgerTimeText(item.timestamp)
                let typeText = item.type.rawValue.capitalized
                let triggerText = item.triggerPrice.map { TrimNumberFormatter.formatPriceGrouped($0, decimals: 5) } ?? "N/A"
                let filledText = item.filledSize > 0 ? TrimNumberFormatter.formatSizeGrouped(item.filledSize, maxDecimals: 5) : "--"
                let statusColor: Color = item.status == "Filled" ? DesignTokens.accentTeal : DesignTokens.textPrimary

                collapsibleLedgerCard(
                    isExpanded: expandedHistory.contains(item.id),
                    onToggle: { toggleExpanded(&expandedHistory, id: item.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), item.baseAsset, valueColor: color)
                        collapsedMetric(store.t(.time), timeText)
                        collapsedMetric(store.t(.filterType), typeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), item.baseAsset, valueColor: color)
                        metricCell(store.t(.time), timeText)
                        metricCell(store.t(.filterType), typeText)
                        metricCell(store.t(.direction), item.side.isLong ? "Long" : "Short", valueColor: color)
                        metricCell(store.t(.obPrice), TrimNumberFormatter.formatPriceGrouped(item.price, decimals: 5))
                        metricCell(store.t(.trigger), triggerText)
                        metricCell(store.t(.filledSize), filledText)
                        metricCell(store.t(.status), item.status, valueColor: statusColor)
                    }
                )
            }
        }
    }

    var balancesSection: some View {
        VStack(spacing: 1) {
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
            .padding(.horizontal, LedgerLayout.cardHorizontalPadding)

            ForEach(store.balances.filter { !hideSmallBalances || $0.usdcValue >= 1.0 }) { b in
                collapsibleLedgerCard(
                    isExpanded: expandedBalances.contains(b.asset),
                    onToggle: { toggleExpanded(&expandedBalances, id: b.asset) },
                    collapsed: {
                        Text(b.asset)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                        Spacer()
                        Text(TrimNumberFormatter.formatUSDC(b.usdcValue))
                            .font(.system(size: 12))
                            .tabularNumber()
                            .foregroundStyle(DesignTokens.textPrimary)
                    },
                    expanded: {
                        metricCell(store.t(.market), b.asset)
                        metricCell(store.t(.quantity), "\(TrimNumberFormatter.formatSize(b.total, maxDecimals: 5)) \(b.asset)")
                        metricCell("USDC", TrimNumberFormatter.formatUSDC(b.usdcValue))
                    }
                )
            }
        }
    }

    var tradeHistorySection: some View {
        VStack(spacing: 1) {
            expandAllHeader(expanded: $expandedFills, allIDs: store.tradeHistory.map(\.id))

            ForEach(store.tradeHistory) { fill in
                let color = sideColor(isLong: fill.side.isLong)
                let timeText = ledgerTimeText(fill.timestamp)
                let sizeText = "\(TrimNumberFormatter.formatSizeGrouped(fill.size, maxDecimals: 5)) \(fill.baseAsset)"
                let closedPnLText = fill.closedPnLUSDC.map { usdcText($0) } ?? "--"
                let closedPnLColor: Color = (fill.closedPnLUSDC ?? 0) >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral

                collapsibleLedgerCard(
                    isExpanded: expandedFills.contains(fill.id),
                    onToggle: { toggleExpanded(&expandedFills, id: fill.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), fill.baseAsset, valueColor: color)
                        collapsedMetric(store.t(.time), timeText)
                        collapsedMetric(store.t(.quantity), sizeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), fill.baseAsset, valueColor: color)
                        metricCell(store.t(.direction), fill.actionLabel, valueColor: color)
                        metricCell(store.t(.obPrice), TrimNumberFormatter.formatPriceGrouped(fill.price, decimals: 5))
                        metricCell(store.t(.time), timeText)
                        metricCell(store.t(.quantity), sizeText)
                        metricCell(store.t(.tradeValue), usdcText(fill.price * fill.size))
                        metricCell(store.t(.closedPnl), closedPnLText, valueColor: fill.closedPnLUSDC == nil ? DesignTokens.textSecondary : closedPnLColor)
                        metricCell(store.t(.fee), usdcText(fill.feeUSDC))
                    }
                )
            }
        }
    }

    var fundingHistorySection: some View {
        VStack(spacing: 1) {
            expandAllHeader(expanded: $expandedFunding, allIDs: store.fundingHistory.map(\.id))

            ForEach(store.fundingHistory) { item in
                let color = sideColor(isLong: item.side.isLong)
                let paymentColor = item.paymentUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = ledgerTimeText(item.timestamp)
                let sizeText = "\(TrimNumberFormatter.formatSizeGrouped(item.positionSize, maxDecimals: 5)) \(item.baseAsset)"
                let paymentText = usdcText(item.paymentUSDC, maxDecimals: 4)
                let rateText = TrimNumberFormatter.formatPercent(item.ratePercent, maxDecimals: 4)

                collapsibleLedgerCard(
                    isExpanded: expandedFunding.contains(item.id),
                    onToggle: { toggleExpanded(&expandedFunding, id: item.id) },
                    collapsed: {
                        collapsedMetric(store.t(.market), item.baseAsset, valueColor: color)
                        collapsedMetric(store.t(.time), timeText)
                        collapsedMetric(store.t(.quantity), sizeText)
                    },
                    expanded: {
                        metricCell(store.t(.market), item.baseAsset, valueColor: color)
                        metricCell(store.t(.time), timeText)
                        metricCell(store.t(.quantity), sizeText)
                        metricCell(store.t(.filterSide), item.side.isLong ? "Long" : "Short", valueColor: color)
                        metricCell(store.t(.payment), paymentText, valueColor: paymentColor)
                        metricCell(store.t(.rate), rateText)
                    }
                )
            }
        }
    }
}
