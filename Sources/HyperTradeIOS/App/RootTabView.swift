import SwiftUI

enum RootTab: Hashable {
    case markets
    case trade
    case account
}

struct RootTabView: View {
    @Bindable var store: TradingStore
    @State private var selectedTab: RootTab = .trade
    @State private var showPairSelector = false
    @State private var showSettings = false
    @State private var showLogin = false

    var body: some View {
        VStack(spacing: 0) {
            TopPersistentBar(
                store: store,
                onTapAccount: { showLogin = true },
                onTapSettings: { showSettings = true }
            )

            Group {
                switch selectedTab {
                case .markets:
                    MarketsView(store: store, onTapPair: { showPairSelector = true })
                case .trade:
                    TradeView(store: store, onTapPair: { showPairSelector = true })
                case .account:
                    AccountView(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DesignTokens.background)

            BottomTabBar(store: store, selectedTab: $selectedTab)
        }
        .background(DesignTokens.background.ignoresSafeArea())
        .sheet(isPresented: $showPairSelector) {
            PairSelectorSheet(store: store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsDrawerView(store: store)
        }
        .sheet(isPresented: $showLogin) {
            TwoFactorLoginSheet(store: store)
        }
    }
}

private struct TopPersistentBar: View {
    @Bindable var store: TradingStore
    let onTapAccount: () -> Void
    let onTapSettings: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DesignTokens.textPrimary)

            HStack(spacing: -5) {
                Circle().fill(DesignTokens.accentTeal).frame(width: 11, height: 11)
                Circle().fill(DesignTokens.accentTeal.opacity(0.65)).frame(width: 9, height: 9)
            }

            Spacer()

            Button(action: onTapAccount) {
                HStack(spacing: 5) {
                    Text(store.authSession?.shortLabel ?? store.t(.login))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9))
                        .foregroundStyle(DesignTokens.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(DesignTokens.surfaceInput)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(DesignTokens.border, lineWidth: 1))
            }

            Spacer()

            Text(statusText)
                .font(.system(size: 9, weight: .bold))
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
                        .font(.system(size: 14))
                    Text(store.language.shortCode)
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(DesignTokens.textPrimary)
            }

            // Light / Dark theme toggle
            Button {
                store.isDarkMode.toggle()
            } label: {
                Image(systemName: store.isDarkMode ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(store.isDarkMode ? DesignTokens.textPrimary : DesignTokens.accentAmber)
            }

            // Settings drawer button
            Button(action: onTapSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15))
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

struct PairHeaderView: View {
    @Bindable var store: TradingStore
    var showSwitch: Bool = false
    var onTapPair: () -> Void = {}
    @State private var toggleOn: Bool = true
    @State private var showStats: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button(action: onTapPair) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(DesignTokens.surfaceInput)
                                .frame(width: 28, height: 28)
                            Text(String(store.activeTicker.baseAsset.prefix(1)))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(DesignTokens.textPrimary)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(store.activeTicker.symbol)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10))
                                    .foregroundStyle(DesignTokens.textSecondary)
                            }
                            Text("\(store.activeTicker.maxLeverage)x")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(DesignTokens.accentTeal)
                        }
                    }
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 1) {
                    Text(String(format: "%.\(store.activeTicker.priceDecimals)f", store.activeTicker.markPrice))
                        .font(.system(size: 14, weight: .semibold))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                    let sign = store.activeTicker.change24h >= 0 ? "+" : ""
                    Text("\(sign)\(String(format: "%.\(store.activeTicker.priceDecimals)f", store.activeTicker.change24h)) / \(sign)\(String(format: "%.2f", store.activeTicker.change24hPercent))%")
                        .font(.system(size: 10, weight: .medium))
                        .tabularNumber()
                        .foregroundStyle(store.activeTicker.change24h >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                }

                Spacer()

                if showSwitch {
                    Toggle("", isOn: $toggleOn)
                        .labelsHidden()
                        .tint(DesignTokens.accentTeal)
                        .scaleEffect(0.8)
                } else {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showStats.toggle()
                        }
                    } label: {
                        Image(systemName: showStats ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .padding(6)
                            .background(DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if showStats && !showSwitch {
                Divider().background(DesignTokens.border)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                    statCell(store.t(.markOracle), "\(String(format: "%.\(store.activeTicker.priceDecimals)f", store.activeTicker.markPrice)) / \(String(format: "%.\(store.activeTicker.priceDecimals)f", store.activeTicker.oraclePrice))")
                    statCell(store.t(.vol24h), formatUSD(store.activeTicker.volume24hUSDC))
                    statCell(store.t(.openInterest), formatUSD(store.activeTicker.openInterestUSDC))
                    statCell(store.t(.fundingCountdown), "\(String(format: "%.4f%%", store.activeTicker.fundingRatePercent)) · 00:44:55", valueColor: DesignTokens.accentTeal)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .background(DesignTokens.surfaceElevated)
        .overlay(alignment: .bottom) {
            Divider().background(DesignTokens.border)
        }
    }

    private func statCell(_ title: String, _ value: String, valueColor: Color = DesignTokens.textPrimary) -> some View {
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

    private func formatUSD(_ value: Double) -> String {
        if value >= 1_000_000_000 { return String(format: "$%.2fB", value / 1_000_000_000) }
        if value >= 1_000_000 { return String(format: "$%.2fM", value / 1_000_000) }
        return String(format: "$%.0f", value)
    }
}

private struct BottomTabBar: View {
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
                    .font(.system(size: 18))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(selectedTab == tab ? DesignTokens.accentTeal : DesignTokens.textSecondary)
            .frame(maxWidth: .infinity)
        }
    }
}
