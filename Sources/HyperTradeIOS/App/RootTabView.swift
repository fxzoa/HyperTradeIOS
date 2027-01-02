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

            if store.isSubmitting {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.t(.submitting))
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                }
                .foregroundStyle(DesignTokens.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(DesignTokens.surfaceInput)
            }

            if let err = store.errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 13))
                    Text(err)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(5)
                    Spacer()
                    Button { store.clearBanner() } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                    }
                    .accessibilityLabel("閉じる")
                }
                .foregroundStyle(DesignTokens.accentCoral)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(DesignTokens.accentCoralMuted)
            } else if let msg = store.statusMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                    Text(msg)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(2)
                    Spacer()
                    Button { store.clearBanner() } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                    }
                    .accessibilityLabel("閉じる")
                }
                .foregroundStyle(DesignTokens.accentTeal)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(DesignTokens.accentTealMuted)
            }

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
        .ignoresSafeArea(.keyboard, edges: .bottom)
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
