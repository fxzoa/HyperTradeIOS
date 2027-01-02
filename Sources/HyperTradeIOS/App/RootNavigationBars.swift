import SwiftUI

struct TopPersistentBar: View {
    @Bindable var store: TradingStore
    let onTapAccount: () -> Void
    let onTapSettings: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onTapAccount) {
                HStack(spacing: 5) {
                    Text(store.walletProfile?.shortAddress ?? store.t(.login))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10))
                        .foregroundStyle(DesignTokens.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(DesignTokens.surfaceInput)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(DesignTokens.border, lineWidth: 1))
            }

            Spacer()

            if let network = store.walletProfile?.network {
                Text(network.label)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(network == .mainnet ? DesignTokens.textPrimary : DesignTokens.accentAmber)
                    .lineLimit(1)
                    .fixedSize()
            }

            Text(statusText)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(statusColor)
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(statusColor.opacity(0.15))
                .clipShape(Capsule())

            // Language switcher (EN / JA / ZH)
            Menu {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        store.language = lang
                    } label: {
                        HStack {
                            Text(lang.displayName)
                            if store.language == lang {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: "globe")
                        .font(.system(size: 15))
                    Text(store.language.shortCode)
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(DesignTokens.textPrimary)
            }

            // Light / Dark theme toggle
            Button {
                store.isDarkMode.toggle()
            } label: {
                Image(systemName: store.isDarkMode ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(store.isDarkMode ? DesignTokens.textPrimary : DesignTokens.accentAmber)
            }

            // Settings drawer button
            Button(action: onTapSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 16))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(DesignTokens.background)
        .overlay(alignment: .bottom) {
            Divider().background(DesignTokens.border)
        }
    }

    private var statusText: String {
        switch store.connectionStatus {
        case .connected: return store.t(.liveConnected)
        case .reconnecting: return store.t(.reconnecting)
        case .mock: return store.t(.mockMode)
        }
    }

    private var statusColor: Color {
        switch store.connectionStatus {
        case .connected: return DesignTokens.accentTeal
        case .reconnecting: return DesignTokens.accentCoral
        case .mock: return DesignTokens.textSecondary
        }
    }
}

struct PairHeaderView<TrailingContent: View>: View {
    @Bindable var store: TradingStore
    var showStatsButton: Bool = true
    var onTapPair: () -> Void = {}
    @ViewBuilder var trailingContent: () -> TrailingContent

    init(
        store: TradingStore,
        showStatsButton: Bool = true,
        onTapPair: @escaping () -> Void = {},
        @ViewBuilder trailingContent: @escaping () -> TrailingContent = { EmptyView() }
    ) {
        self.store = store
        self.showStatsButton = showStatsButton
        self.onTapPair = onTapPair
        self.trailingContent = trailingContent
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button(action: onTapPair) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 2) {
                            Text(store.activeTicker.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .foregroundStyle(DesignTokens.textPrimary)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                        let sign = store.activeTicker.change24h >= 0 ? "+" : ""
                        let changeDecimals = min(store.activeTicker.priceDecimals, 4)
                        Text("\(sign)\(TrimNumberFormatter.formatPrice(store.activeTicker.change24h, decimals: changeDecimals)) / \(TrimNumberFormatter.formatPercent(store.activeTicker.change24hPercent, maxDecimals: 1, signed: true))")
                            .font(.system(size: 10, weight: .medium))
                            .tabularNumber()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(store.activeTicker.change24h >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                    }
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)

                VStack(alignment: .leading, spacing: 1) {
                    Text(TrimNumberFormatter.formatChartPrice(store.activeTicker.markPrice, decimals: TrimNumberFormatter.headerPriceDecimals(for: store.activeTicker.markPrice)))
                        .font(.system(size: 14, weight: .semibold))
                        .tabularNumber()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .priceFlash(store.activeTicker.markPrice, identity: store.activeTicker.symbol)
                    Text("\(store.t(.maxShort)) \(store.activeTicker.maxLeverage)x")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .foregroundStyle(DesignTokens.accentTeal)
                }

                Spacer(minLength: 2)

                if showStatsButton {
                    HStack(spacing: 8) {
                        inlineStatCell("Vol", TrimNumberFormatter.formatCompactUSD(store.activeTicker.volume24hUSDC, maxDecimals: 0))
                        inlineStatCell("OI", TrimNumberFormatter.formatCompactUSD(store.activeTicker.openInterestUSDC, maxDecimals: 0))
                        inlineStatCell(
                            "Funding",
                            TrimNumberFormatter.formatPercent(store.activeTicker.fundingRatePercent, maxDecimals: 2),
                            valueColor: store.activeTicker.fundingRatePercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral
                        )
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                trailingContent()
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
        .background(DesignTokens.surfaceElevated)
        .overlay(alignment: .bottom) {
            Divider().background(DesignTokens.border)
        }
    }

    private func inlineStatCell(_ title: String, _ value: String, valueColor: Color = DesignTokens.textPrimary) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(DesignTokens.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .tabularNumber()
                .lineLimit(1)
                .foregroundStyle(valueColor)
        }
    }
}

struct BottomTabBar: View {
    @Bindable var store: TradingStore
    @Binding var selectedTab: RootTab

    var body: some View {
        HStack {
            tabItem(.markets, icon: "chart.bar.xaxis", label: store.t(.tabMarkets))
            tabItem(.trade, icon: "arrow.left.arrow.right.circle.fill", label: store.t(.tabTrade))
            tabItem(.account, icon: "person.crop.circle", label: store.t(.tabAccount))
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(DesignTokens.surfaceElevated)
        .overlay(alignment: .top) {
            Divider().background(DesignTokens.border)
        }
    }

    private func tabItem(_ tab: RootTab, icon: String, label: String) -> some View {
        Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 19))
                Text(label)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(selectedTab == tab ? DesignTokens.accentTeal : DesignTokens.textSecondary)
            .frame(maxWidth: .infinity)
        }
    }
}
