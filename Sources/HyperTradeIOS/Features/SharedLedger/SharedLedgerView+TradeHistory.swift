import SwiftUI

extension SharedLedgerView {
    private var tradeMarketOptions: [String] {
        let markets = Set(store.tradeHistory.map(\.baseAsset)).sorted()
        return ["All"] + markets
    }

    private var filteredTradeHistory: [TradeFill] {
        store.tradeHistory.filter { fill in
            let matchesType: Bool
            switch tradeTypeFilter {
            case "Open": matchesType = fill.actionLabel.localizedCaseInsensitiveContains("Open")
            case "Close": matchesType = fill.actionLabel.localizedCaseInsensitiveContains("Close")
            default: matchesType = true
            }
            let matchesSide: Bool
            switch tradeSideFilter {
            case "Long": matchesSide = fill.side.isLong
            case "Short": matchesSide = !fill.side.isLong
            default: matchesSide = true
            }
            let matchesRole = (tradeRoleFilter == "All") || (fill.role.caseInsensitiveCompare(tradeRoleFilter) == .orderedSame)
            let matchesMarket = (tradeMarketFilter == "All") || (fill.baseAsset == tradeMarketFilter)
            return matchesType && matchesSide && matchesRole && matchesMarket
        }
    }

    private func tradeFilterMenu(title: String, selection: Binding<String>, options: [String]) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    selection.wrappedValue = option
                } label: {
                    HStack {
                        Text(option)
                        if selection.wrappedValue == option {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 2) {
                Text(selection.wrappedValue == "All" ? title : selection.wrappedValue)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9))
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(selection.wrappedValue == "All" ? DesignTokens.accentTeal : DesignTokens.textPrimary)
        }
    }

    private func tradeTimeCell(_ fill: TradeFill) -> some View {
        let timeText = ledgerTimeText(fill.timestamp)
        return VStack(alignment: .leading, spacing: 2) {
            Text(store.t(.time))
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
            HStack(spacing: 4) {
                Text(timeText)
                    .font(.system(size: 12, weight: .medium))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
                if let hash = fill.txHash,
                   !hash.isEmpty,
                   let url = URL(string: "https://app.hyperliquid.xyz/explorer/tx/\(hash)") {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.accentTeal)
                    }
                }
            }
        }
    }

    var tradeHistorySection: some View {
        let fills = filteredTradeHistory
        return VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    tradeFilterMenu(title: store.t(.filterType), selection: $tradeTypeFilter, options: ["All", "Open", "Close"])
                    tradeFilterMenu(title: store.t(.filterSide), selection: $tradeSideFilter, options: ["All", "Long", "Short"])
                    tradeFilterMenu(title: store.t(.filterRole), selection: $tradeRoleFilter, options: ["All", "Maker", "Taker"])
                    tradeFilterMenu(title: store.t(.filterMarket), selection: $tradeMarketFilter, options: tradeMarketOptions)
                    Spacer(minLength: 4)
                    ledgerExpandToggleButton(isExpandedEmpty: expandedFills.isEmpty) {
                        if expandedFills.isEmpty {
                            expandedFills = Set(fills.map(\.id))
                        } else {
                            expandedFills.removeAll()
                        }
                    }
                }
                .padding(.horizontal, LedgerLayout.cardHorizontalPadding + 2)
                .padding(.vertical, 4)
            }

            if fills.isEmpty {
                Text("—")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                ForEach(fills) { fill in
                    let color = sideColor(isLong: fill.side.isLong)
                    let sizeText = "\(TrimNumberFormatter.formatSizeGrouped(fill.size, maxDecimals: 5)) \(fill.baseAsset)"
                    let closedPnLText = fill.closedPnLUSDC.map { usdcText($0) } ?? "--"
                    let closedPnLColor: Color = (fill.closedPnLUSDC ?? 0) >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral

                    collapsibleLedgerCard(
                        isExpanded: expandedFills.contains(fill.id),
                        onToggle: { toggleExpanded(&expandedFills, id: fill.id) },
                        collapsed: {
                            collapsedMetric(store.t(.market), fill.baseAsset, valueColor: color)
                            tradeTimeCell(fill)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            collapsedMetric(store.t(.quantity), sizeText)
                        },
                        expanded: {
                            metricCell(store.t(.market), fill.baseAsset, valueColor: color)
                            metricCell(store.t(.direction), fill.actionLabel, valueColor: color)
                            metricCell(store.t(.obPrice), TrimNumberFormatter.formatPriceGrouped(fill.price, decimals: 5))
                            tradeTimeCell(fill)
                            metricCell(store.t(.quantity), sizeText)
                            metricCell(store.t(.tradeValue), usdcText(fill.price * fill.size))
                            metricCell(store.t(.closedPnl), closedPnLText, valueColor: fill.closedPnLUSDC == nil ? DesignTokens.textSecondary : closedPnLColor)
                            metricCell(store.t(.fee), usdcText(fill.feeUSDC))
                        }
                    )
                }
            }
        }
    }
}
