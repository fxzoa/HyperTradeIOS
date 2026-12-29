import SwiftUI

extension SharedLedgerView {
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
                let isExpanded = expandedOrders.contains(order.id)
                let sideColor = order.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(order.createdAt, includeTime: true)
                let typeText = order.type.rawValue.capitalized
                let priceText = TrimNumberFormatter.formatPriceGrouped(order.price, decimals: 5)
                let sizeText = TrimNumberFormatter.formatSizeGrouped(order.size, maxDecimals: 5)
                let triggerText = order.triggerPrice.map { TrimNumberFormatter.formatPriceGrouped($0, decimals: 5) } ?? "N/A"
                let orderValueText = "\(TrimNumberFormatter.formatUSDC(order.price * order.size, maxDecimals: 2, withSymbol: false)) USDC"

                VStack(spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            if isExpanded { expandedOrders.remove(order.id) } else { expandedOrders.insert(order.id) }
                        }
                    } label: {
                        if isExpanded {
                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                                alignment: .leading,
                                spacing: 10
                            ) {
                                metricCell(store.t(.market), order.baseAsset, valueColor: sideColor)
                                metricCell("Time", timeText)
                                metricCell("Type", typeText)
                                metricCell("Direction", order.side.isLong ? "Long" : "Short", valueColor: sideColor)
                                metricCell(store.t(.obPrice), priceText)
                                metricCell(store.t(.trigger), triggerText)
                                metricCell("Size", sizeText)
                                metricCell(store.t(.orderValue), orderValueText)
                                metricCell("Reduce Only", order.reduceOnly ? "Yes" : "No")
                            }
                        } else {
                            HStack(alignment: .top, spacing: 8) {
                                metricCell(store.t(.market), order.baseAsset, valueColor: sideColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Type", typeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Size", sizeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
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

                            Spacer()

                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    _ = expandedOrders.remove(order.id)
                                }
                            } label: {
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
        }
    }

    var orderHistorySection: some View {
        VStack(spacing: 8) {
            ForEach(store.orderHistory) { item in
                let isExpanded = expandedHistory.contains(item.id)
                let sideColor = item.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(item.timestamp, includeTime: true)
                let typeText = item.type.rawValue.capitalized
                let triggerText = item.triggerPrice.map { TrimNumberFormatter.formatPrice($0, decimals: 5) } ?? "N/A"
                let filledText = item.filledSize > 0 ? TrimNumberFormatter.formatSizeGrouped(item.filledSize, maxDecimals: 5) : "--"
                let statusColor: Color = item.status == "Filled" ? DesignTokens.accentTeal : DesignTokens.textPrimary

                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedHistory.remove(item.id) } else { expandedHistory.insert(item.id) }
                    } label: {
                        if isExpanded {
                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                                alignment: .leading,
                                spacing: 10
                            ) {
                                metricCell(store.t(.market), item.baseAsset, valueColor: sideColor)
                                metricCell("Time", timeText)
                                metricCell("Type", typeText)
                                metricCell("Direction", item.side.isLong ? "Long" : "Short", valueColor: sideColor)
                                metricCell(store.t(.obPrice), TrimNumberFormatter.formatPrice(item.price, decimals: 5))
                                metricCell(store.t(.trigger), triggerText)
                                metricCell(store.t(.filledSize), filledText)
                                metricCell("Status", item.status, valueColor: statusColor)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 8) {
                                metricCell(store.t(.market), item.baseAsset, valueColor: sideColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Time", timeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Type", typeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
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
                        Button {
                            expandedHistory.remove(item.id)
                        } label: {
                            HStack {
                                Spacer()
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10))
                                    .foregroundStyle(DesignTokens.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    private func ledgerExpandToggleButton(isExpandedEmpty: Bool, onToggle: @escaping () -> Void) -> some View {
        Button(isExpandedEmpty ? store.t(.expandAll) : store.t(.collapseAll), action: onToggle)
            .font(.system(size: 11))
            .foregroundStyle(DesignTokens.accentTeal)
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

    var tradeHistorySection: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                ledgerExpandToggleButton(isExpandedEmpty: expandedFills.isEmpty) {
                    if expandedFills.isEmpty {
                        expandedFills = Set(store.tradeHistory.map(\.id))
                    } else {
                        expandedFills.removeAll()
                    }
                }
            }
            .padding(.horizontal, 12)

            ForEach(store.tradeHistory) { fill in
                let isExpanded = expandedFills.contains(fill.id)
                let sideColor = fill.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(fill.timestamp, includeTime: true)
                let sizeText = "\(TrimNumberFormatter.formatSizeGrouped(fill.size, maxDecimals: 5)) \(fill.baseAsset)"
                let tradeValueText = "\(TrimNumberFormatter.formatUSDC(fill.price * fill.size, maxDecimals: 2, withSymbol: false)) USDC"
                let feeText = "\(TrimNumberFormatter.formatUSDC(fill.feeUSDC, maxDecimals: 2, withSymbol: false)) USDC"
                let closedPnLText = fill.closedPnLUSDC.map {
                    "\(TrimNumberFormatter.formatUSDC($0, maxDecimals: 2, withSymbol: false)) USDC"
                } ?? "--"
                let closedPnLColor: Color = (fill.closedPnLUSDC ?? 0) >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral

                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedFills.remove(fill.id) } else { expandedFills.insert(fill.id) }
                    } label: {
                        if isExpanded {
                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                                alignment: .leading,
                                spacing: 10
                            ) {
                                metricCell(store.t(.market), fill.baseAsset, valueColor: sideColor)
                                metricCell("Direction", fill.actionLabel, valueColor: sideColor)
                                metricCell(store.t(.obPrice), TrimNumberFormatter.formatPrice(fill.price, decimals: 5))
                                metricCell("Time", timeText)
                                metricCell("Size", sizeText)
                                metricCell("Trade Value", tradeValueText)
                                metricCell(store.t(.closedPnl), closedPnLText, valueColor: fill.closedPnLUSDC == nil ? DesignTokens.textSecondary : closedPnLColor)
                                metricCell(store.t(.fee), feeText)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 8) {
                                metricCell(store.t(.market), fill.baseAsset, valueColor: sideColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Time", timeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Size", sizeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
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
                        Button {
                            expandedFills.remove(fill.id)
                        } label: {
                            HStack {
                                Spacer()
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10))
                                    .foregroundStyle(DesignTokens.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }

    var fundingHistorySection: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                ledgerExpandToggleButton(isExpandedEmpty: expandedFunding.isEmpty) {
                    if expandedFunding.isEmpty {
                        expandedFunding = Set(store.fundingHistory.map(\.id))
                    } else {
                        expandedFunding.removeAll()
                    }
                }
            }
            .padding(.horizontal, 12)

            ForEach(store.fundingHistory) { item in
                let isExpanded = expandedFunding.contains(item.id)
                let sideColor = item.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let paymentColor = item.paymentUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let timeText = TrimNumberFormatter.formatJST(item.timestamp, includeTime: true)
                let sizeText = "\(TrimNumberFormatter.formatSizeGrouped(item.positionSize, maxDecimals: 5)) \(item.baseAsset)"
                let paymentText = "\(TrimNumberFormatter.formatUSDC(item.paymentUSDC, maxDecimals: 4, withSymbol: false)) USDC"
                let rateText = TrimNumberFormatter.formatPercent(item.ratePercent, maxDecimals: 4)

                VStack(spacing: 8) {
                    Button {
                        if isExpanded { expandedFunding.remove(item.id) } else { expandedFunding.insert(item.id) }
                    } label: {
                        if isExpanded {
                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                                alignment: .leading,
                                spacing: 10
                            ) {
                                metricCell(store.t(.market), item.baseAsset, valueColor: sideColor)
                                metricCell("Time", timeText)
                                metricCell("Size", sizeText)
                                metricCell("Side", item.side.isLong ? "Long" : "Short", valueColor: sideColor)
                                metricCell(store.t(.payment), paymentText, valueColor: paymentColor)
                                metricCell(store.t(.rate), rateText)
                            }
                        } else {
                            HStack(alignment: .top, spacing: 8) {
                                metricCell(store.t(.market), item.baseAsset, valueColor: sideColor)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Time", timeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                metricCell("Size", sizeText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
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
                        Button {
                            expandedFunding.remove(item.id)
                        } label: {
                            HStack {
                                Spacer()
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10))
                                    .foregroundStyle(DesignTokens.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .tradingCardStyle()
                .padding(.horizontal, 12)
            }
        }
    }
}
