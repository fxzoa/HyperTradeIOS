import SwiftUI

extension SharedLedgerView {
    var positionsSection: some View {
        let totalPnL = store.positions.reduce(0.0) { $0 + $1.unrealizedPnL }
        let totalMargin = store.positions.reduce(0.0) { $0 + $1.marginUSDC }

        return VStack(spacing: 2) {
            positionsSummaryStrip(totalPnL: totalPnL, totalMargin: totalMargin)
            ForEach(store.positions) { pos in
                positionCard(pos)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func positionsSummaryStrip(totalPnL: Double, totalMargin: Double) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(store.t(.totalUnrealizedPnl))
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.textSecondary)
                Text(TrimNumberFormatter.formatSignedIntegerUSDC(totalPnL))
                    .font(.system(size: 15, weight: .bold))
                    .tabularNumber()
                    .foregroundStyle(totalPnL >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
            }

            Divider().frame(height: 22).background(DesignTokens.border)

            VStack(alignment: .leading, spacing: 1) {
                Text(store.t(.margin))
                    .font(.system(size: 10))
                    .foregroundStyle(DesignTokens.textSecondary)
                Text(TrimNumberFormatter.formatIntegerUSDC(totalMargin))
                    .font(.system(size: 13, weight: .semibold))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
            }

            Spacer()

            HStack(spacing: 8) {
                Button(store.t(.expandAll)) {
                    expandedPositions = Set(store.positions.map(\.id))
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.accentTeal)
                Button(store.t(.collapseAll)) {
                    expandedPositions.removeAll()
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .tradingCardStyle()
        .padding(.horizontal, LedgerLayout.cardHorizontalPadding)
    }

    private func positionCard(_ pos: Position) -> some View {
        let isExpanded = expandedPositions.contains(pos.id)
        let sideColor = pos.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
        let sideBg = pos.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted
        let pnlColor = pos.unrealizedPnL >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
        let pnlBg = pos.unrealizedPnL >= 0 ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted

        return HStack(spacing: 0) {
            Rectangle()
                .fill(sideColor)
                .frame(width: 3)

            VStack(spacing: 6) {
                Button {
                    toggleExpanded(&expandedPositions, id: pos.id)
                } label: {
                    HStack(alignment: .center, spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(pos.baseAsset)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                Text(pos.side.isLong ? "LONG" : "SHORT")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(sideColor)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1.5)
                                    .background(sideBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                Text("\(pos.leverage)x")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(DesignTokens.textSecondary)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1.5)
                                    .background(DesignTokens.surfaceInput)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                            }
                            Text("\(TrimNumberFormatter.formatSizeGrouped(pos.size)) \(pos.baseAsset)")
                                .font(.system(size: 11.5))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textSecondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(TrimNumberFormatter.formatSignedIntegerUSDC(pos.unrealizedPnL))
                                .font(.system(size: 15, weight: .bold))
                                .tabularNumber()
                                .foregroundStyle(pnlColor)
                            Text(TrimNumberFormatter.formatPercent(pos.roePercent, maxDecimals: 1, signed: true))
                                .font(.system(size: 10.5, weight: .semibold))
                                .tabularNumber()
                                .foregroundStyle(pnlColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(pnlBg)
                                .clipShape(Capsule())
                        }

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(DesignTokens.textTertiary)
                    }
                }
                .buttonStyle(.plain)

                if isExpanded {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                        metricCell(store.t(.entryPrice), TrimNumberFormatter.formatPriceGrouped(pos.entryPrice, decimals: 5))
                            .priceFlash(pos.entryPrice, identity: "\(pos.id.uuidString)-entry")
                        metricCell(store.t(.markPrice), TrimNumberFormatter.formatPriceGrouped(pos.markPrice, decimals: 5))
                            .priceFlash(pos.markPrice, identity: "\(pos.id.uuidString)-mark")
                        metricCell(
                            store.t(.liqPrice),
                            pos.liquidationPrice > 0 ? TrimNumberFormatter.formatChartPrice(pos.liquidationPrice, decimals: 5) : "—",
                            valueColor: pos.liquidationPrice > 0 ? DesignTokens.accentCoral : DesignTokens.textTertiary
                        )
                        .priceFlash(pos.liquidationPrice, identity: "\(pos.id.uuidString)-liq")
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
                        pillActionButton(store.t(.limitClose), style: .neutral) {
                            limitCloseTarget = pos
                        }
                        pillActionButton(store.t(.marketClose), style: .coral) {
                            confirmMarketCloseTarget = pos
                        }
                        pillActionButton(store.t(.trailingStop), style: .neutral) {
                            trailingTarget = pos
                        }
                        if store.settings.reverseConfirm {
                            pillActionButton(store.t(.reversePosition), style: .amber) {
                                confirmReverseTarget = pos
                            }
                        }
                    }
                    .disabled(store.isSubmitting)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
        }
        .tradingCardStyle()
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cardRadius))
        .padding(.horizontal, LedgerLayout.cardHorizontalPadding)
    }
}
