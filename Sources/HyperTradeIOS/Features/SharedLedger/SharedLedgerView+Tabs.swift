import SwiftUI

extension SharedLedgerView {
    var positionsSection: some View {
        let totalPnL = store.positions.reduce(0.0) { $0 + $1.unrealizedPnL }
        let totalMargin = store.positions.reduce(0.0) { $0 + $1.marginUSDC }

        return VStack(spacing: 5) {
            // Compact summary strip
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.language == .ja ? "合計未実現PnL" : "Total uPnL")
                        .font(.system(size: 9))
                        .foregroundStyle(DesignTokens.textSecondary)
                    Text(TrimNumberFormatter.formatSignedIntegerUSDC(totalPnL))
                        .font(.system(size: 14, weight: .bold))
                        .tabularNumber()
                        .foregroundStyle(totalPnL >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                }

                Divider().frame(height: 22).background(DesignTokens.border)

                VStack(alignment: .leading, spacing: 1) {
                    Text(store.t(.margin))
                        .font(.system(size: 9))
                        .foregroundStyle(DesignTokens.textSecondary)
                    Text(TrimNumberFormatter.formatIntegerUSDC(totalMargin))
                        .font(.system(size: 12, weight: .semibold))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button(store.t(.expandAll)) {
                        expandedPositions = Set(store.positions.map(\.id))
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.accentTeal)
                    Button(store.t(.collapseAll)) {
                        expandedPositions.removeAll()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.textSecondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .tradingCardStyle()
            .padding(.horizontal, 6)

            ForEach(store.positions) { pos in
                let isExpanded = expandedPositions.contains(pos.id)
                let sideColor = pos.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let sideBg = pos.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted
                let pnlColor = pos.unrealizedPnL >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let pnlBg = pos.unrealizedPnL >= 0 ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted

                HStack(spacing: 0) {
                    // Left directional accent rail
                    Rectangle()
                        .fill(sideColor)
                        .frame(width: 3)

                    VStack(spacing: 6) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                if isExpanded { expandedPositions.remove(pos.id) } else { expandedPositions.insert(pos.id) }
                            }
                        } label: {
                            HStack(alignment: .center, spacing: 6) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 4) {
                                        Text(pos.baseAsset)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(DesignTokens.textPrimary)
                                        Text(pos.side.isLong ? "LONG" : "SHORT")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(sideColor)
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1.5)
                                            .background(sideBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                        Text("\(pos.leverage)x")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(DesignTokens.textSecondary)
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1.5)
                                            .background(DesignTokens.surfaceInput)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                    }
                                    Text("\(TrimNumberFormatter.formatSizeGrouped(pos.size)) \(pos.baseAsset)")
                                        .font(.system(size: 10.5))
                                        .tabularNumber()
                                        .foregroundStyle(DesignTokens.textSecondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(TrimNumberFormatter.formatSignedIntegerUSDC(pos.unrealizedPnL))
                                        .font(.system(size: 14, weight: .bold))
                                        .tabularNumber()
                                        .foregroundStyle(pnlColor)
                                    Text(TrimNumberFormatter.formatPercent(pos.roePercent, maxDecimals: 1, signed: true))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .tabularNumber()
                                        .foregroundStyle(pnlColor)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(pnlBg)
                                        .clipShape(Capsule())
                                }

                                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(DesignTokens.textTertiary)
                            }
                        }
                        .buttonStyle(.plain)

                        if isExpanded {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                                metricCell(store.t(.entryPrice), TrimNumberFormatter.formatPriceGrouped(pos.entryPrice, decimals: 5))
                                metricCell(store.t(.markPrice), TrimNumberFormatter.formatPriceGrouped(pos.markPrice, decimals: 5))
                                metricCell(
                                    store.t(.liqPrice),
                                    pos.liquidationPrice > 0 ? TrimNumberFormatter.formatChartPrice(pos.liquidationPrice, decimals: 5) : "—",
                                    valueColor: pos.liquidationPrice > 0 ? DesignTokens.accentCoral : DesignTokens.textTertiary
                                )
                                metricCell(store.t(.positionValue), "\(TrimNumberFormatter.formatIntegerUSDC(pos.positionValueUSDC, withSymbol: false)) USDC")
                                metricCell(store.t(.margin), TrimNumberFormatter.formatIntegerUSDC(pos.marginUSDC))
                                metricCell(
                                    store.t(.funding),
                                    TrimNumberFormatter.formatIntegerUSDC(pos.fundingPaidUSDC),
                                    valueColor: pos.fundingPaidUSDC >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                                )
                            }
                            .padding(6)
                            .background(DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 6))

                            HStack(spacing: 5) {
                                pillActionButton(store.t(.limitClose), fg: DesignTokens.textPrimary, bg: DesignTokens.surfaceInput, border: DesignTokens.border) {
                                    limitCloseTarget = pos
                                }
                                pillActionButton(store.t(.marketClose), fg: DesignTokens.accentCoral, bg: DesignTokens.accentCoralMuted, border: DesignTokens.accentCoral.opacity(0.45)) {
                                    confirmMarketCloseTarget = pos
                                }
                                pillActionButton(store.t(.trailingStop), fg: DesignTokens.textPrimary, bg: DesignTokens.surfaceInput, border: DesignTokens.border) {
                                    trailingTarget = pos
                                }
                                pillActionButton(store.t(.reversePosition), fg: DesignTokens.accentAmber, bg: DesignTokens.accentAmber.opacity(0.14), border: DesignTokens.accentAmber.opacity(0.45)) {
                                    confirmReverseTarget = pos
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                }
                .tradingCardStyle()
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cardRadius))
                .padding(.horizontal, 6)
            }
        }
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
                let isExpanded = expandedOrders.contains(order.id)
                let sideColor = order.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
                let sideBg = order.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted

                HStack(spacing: 0) {
                    Rectangle()
                        .fill(sideColor)
                        .frame(width: 3)

                    VStack(spacing: 8) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                if isExpanded { expandedOrders.remove(order.id) } else { expandedOrders.insert(order.id) }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(order.baseAsset)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                Text(order.side.isLong ? "BUY" : "SELL")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(sideColor)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(sideBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                Spacer()
                                Text(TrimNumberFormatter.formatPriceGrouped(order.price, decimals: 5))
                                    .font(.system(size: 12, weight: .semibold))
                                    .tabularNumber()
                                    .foregroundStyle(DesignTokens.textPrimary)
                                Spacer()
                                Text(TrimNumberFormatter.formatSizeGrouped(order.size, maxDecimals: 5))
                                    .font(.system(size: 12))
                                    .tabularNumber()
                                    .foregroundStyle(DesignTokens.textSecondary)
                                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 10))
                                    .foregroundStyle(DesignTokens.textTertiary)
                            }
                        }
                        .buttonStyle(.plain)

                        if isExpanded {
                            HStack(spacing: 10) {
                                metricCell(store.t(.trigger), order.triggerPrice.map { TrimNumberFormatter.formatPriceGrouped($0, decimals: 5) } ?? "—")
                                metricCell(store.t(.orderValue), TrimNumberFormatter.formatIntegerUSDC(order.price * order.size))
                                Spacer()
                                pillActionButton(store.t(.modifyOrder), fg: DesignTokens.accentTeal, bg: DesignTokens.accentTealMuted, border: DesignTokens.accentTeal.opacity(0.4)) {
                                    modifyOrderTarget = order
                                }
                                .frame(maxWidth: 84)
                                pillActionButton(store.t(.cancel), fg: DesignTokens.accentCoral, bg: DesignTokens.accentCoralMuted, border: DesignTokens.accentCoral.opacity(0.4)) {
                                    store.cancelOrder(id: order.id)
                                }
                                .frame(maxWidth: 74)
                            }
                            .padding(8)
                            .background(DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .tradingCardStyle()
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cardRadius))
                .padding(.horizontal, 6)
            }
        }
    }

    var orderHistorySection: some View {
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

    var balancesSection: some View {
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

    var tradeHistorySection: some View {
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
                            metricCell(store.t(.closedPnl), fill.closedPnLUSDC.map { TrimNumberFormatter.formatSignedIntegerUSDC($0) } ?? "--", valueColor: (fill.closedPnLUSDC ?? 0) >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        }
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
}
