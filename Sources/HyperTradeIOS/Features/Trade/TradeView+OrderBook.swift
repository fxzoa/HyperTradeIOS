import SwiftUI

extension TradeView {
    var orderBookColumn: some View {
        let priceDecimals = max(0, store.tickDecimals(for: store.selectedTickSize))
        let displayBook: OrderBookSnapshot = {
            if store.orderBook.asks.count == 5 && store.orderBook.bids.count == 5 {
                return store.orderBook
            }
            return store.orderBook.grouped(by: store.selectedTickSize, maxLevels: 5)
        }()
        return VStack(spacing: 4) {
            HStack {
                Text(store.t(.obPrice))
                Spacer()
                Text(store.t(.obSize))
            }
            .font(.system(size: 11))
            .foregroundStyle(DesignTokens.textSecondary)

            if store.orderBookDisplayMode != .bidsOnly {
                ForEach(displayBook.asks) { level in
                    orderBookRow(level, decimals: priceDecimals)
                }
            }

            Text("$\(TrimNumberFormatter.formatPriceGrouped(displayBook.midPrice, decimals: priceDecimals))")
                .font(.system(size: 15, weight: .bold))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
                .priceFlash(displayBook.midPrice, identity: displayBook.symbol)
                .padding(.vertical, 4)

            if store.orderBookDisplayMode != .asksOnly {
                ForEach(displayBook.bids) { level in
                    orderBookRow(level, decimals: priceDecimals)
                }
            }

            HStack(spacing: 4) {
                Menu {
                    ForEach(store.tickOptions(for: store.activeTicker), id: \.self) { opt in
                        Button(store.formatTick(opt)) {
                            store.updateTickSize(opt)
                        }
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text(store.formatTick(store.selectedTickSize))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9))
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DesignTokens.textPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(DesignTokens.surfaceInput)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .fixedSize(horizontal: true, vertical: false)
                }

                Spacer()

                modeIcon(.split, systemName: "rectangle.split.1x2")
                modeIcon(.asksOnly, systemName: "rectangle.topthird.inset.filled")
                modeIcon(.bidsOnly, systemName: "rectangle.bottomthird.inset.filled")
            }
            .padding(.top, 4)
        }
        .padding(8)
        .tradingCardStyle()
    }

    func modeIcon(_ mode: OrderBookDisplayMode, systemName: String) -> some View {
        Button {
            store.orderBookDisplayMode = mode
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 12))
                .foregroundStyle(store.orderBookDisplayMode == mode ? DesignTokens.accentTeal : DesignTokens.textTertiary)
        }
    }

    func orderBookRow(_ level: OrderBookLevel, decimals: Int) -> some View {
        Button {
            store.orderDraft.type = .limit
            store.orderDraft.priceText = TrimNumberFormatter.formatPrice(level.price, decimals: decimals)
        } label: {
            ZStack(alignment: .trailing) {
                GeometryReader { geo in
                    let barWidth = level.depthRatio > 0 ? max(4, geo.size.width * level.depthRatio) : 0
                    Rectangle()
                        .fill(level.side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                        .frame(width: barWidth)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .animation(store.settings.animateBook ? .easeOut(duration: 0.25) : nil, value: level.depthRatio)
                }
                HStack {
                    Text(TrimNumberFormatter.formatPriceGrouped(level.price, decimals: decimals))
                        .lineLimit(1)
                        .foregroundStyle(level.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        .priceFlash(level.price, identity: "\(store.orderBook.symbol)-\(level.side.rawValue)-\(level.id)")
                    Spacer()
                    Text(level.sizeUSDC > 0 ? TrimNumberFormatter.formatInteger(level.sizeUSDC) : "-")
                        .lineLimit(1)
                        .foregroundStyle(level.sizeUSDC > 0 ? DesignTokens.textPrimary : DesignTokens.textTertiary)
                }
                .font(.system(size: 12))
                .tabularNumber()
                .padding(.horizontal, 2)
            }
            .frame(height: 19)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    func sideSegment(_ side: TradeSide, _ title: String) -> some View {
        Button {
            store.orderDraft.side = side
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(
                    store.orderDraft.side == side
                        ? (side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        : DesignTokens.textSecondary
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    store.orderDraft.side == side
                        ? (side.isLong ? DesignTokens.accentTealMuted : DesignTokens.accentCoralMuted)
                        : .clear
                )
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.controlRadius))
        }
    }

    /// Same look as `pickerPill` without the chevron: a value, not a control.
    func infoPill(_ title: String) -> some View {
        Text(title)
            .lineLimit(1)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(DesignTokens.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .fixedSize(horizontal: true, vertical: false)
    }

    func pickerPill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(title)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8))
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(DesignTokens.textPrimary)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(DesignTokens.border, lineWidth: 1))
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}
