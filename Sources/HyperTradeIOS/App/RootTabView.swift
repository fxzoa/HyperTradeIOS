import SwiftUI

enum RootTab: Hashable {
    case markets
    case trade
    case account
}

struct RootTabView: View {
    @Bindable var store: TradingStore
    @State private var selectedTab: RootTab = .trade

    var body: some View {
        VStack(spacing: 0) {
            TopPersistentBar(store: store)

            Group {
                switch selectedTab {
                case .markets:
                    MarketsView(store: store)
                case .trade:
                    TradeView(store: store)
                case .account:
                    AccountView(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DesignTokens.background)

            BottomTabBar(store: store, selectedTab: $selectedTab)
        }
        .background(DesignTokens.background.ignoresSafeArea())
    }
}

private struct TopPersistentBar: View {
    @Bindable var store: TradingStore

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DesignTokens.textPrimary)

            // Double-circle brand mark inspired by reference UI
            HStack(spacing: -5) {
                Circle().fill(DesignTokens.accentTeal).frame(width: 12, height: 12)
                Circle().fill(DesignTokens.accentTeal.opacity(0.65)).frame(width: 10, height: 10)
            }

            Spacer()

            HStack(spacing: 6) {
                Text("you@ex...")
                    .font(.system(size: 12, weight: .medium))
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

            Spacer()

            // Connection indicator badge
            Text(statusText)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(statusColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(statusColor.opacity(0.15))
                .clipShape(Capsule())

            // Globe language switcher (EN / JA / ZH)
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
                    Text(store.language.shortCode)
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(DesignTokens.textPrimary)
            }

            Image(systemName: "gearshape")
                .font(.system(size: 15))
                .foregroundStyle(DesignTokens.textSecondary)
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
    @State private var toggleOn: Bool = true

    var body: some View {
        HStack(spacing: 10) {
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

            VStack(alignment: .leading, spacing: 1) {
                Text(String(format: "%.\(store.activeTicker.priceDecimals)f", store.activeTicker.markPrice))
                    .font(.system(size: 14, weight: .semibold))
                    .tabularNumber()
                    .foregroundStyle(DesignTokens.textPrimary)
                let sign = store.activeTicker.change24h >= 0 ? "+" : ""
                Text("\(sign)\(String(format: "%.5f", store.activeTicker.change24h)) / \(sign)\(String(format: "%.2f", store.activeTicker.change24hPercent))%")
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
                Image(systemName: "chevron.down")
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(DesignTokens.surfaceElevated)
        .overlay(alignment: .bottom) {
            Divider().background(DesignTokens.border)
        }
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
