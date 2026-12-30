import SwiftUI

struct SettingsDrawerView: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(store.t(.settingsTrading)) {
                    Toggle(store.t(.keepAlive), isOn: $store.settings.keepAlive)
                    Toggle(store.t(.orderConfirm), isOn: $store.settings.orderConfirm)
                    Toggle(store.t(.closeConfirm), isOn: $store.settings.closeConfirm)
                    Toggle(store.t(.reverseConfirm), isOn: $store.settings.reverseConfirm)
                }

                Section(store.t(.settingsOrderBook)) {
                    Toggle(store.t(.clickBookSetSize), isOn: $store.settings.clickBookSetSize)
                    Toggle(store.t(.animateBook), isOn: $store.settings.animateBook)
                }

                Section(store.t(.settingsDisplay)) {
                    Toggle(store.t(.showChartTrades), isOn: $store.settings.showChartTrades)
                    Toggle(store.t(.showPnl), isOn: $store.settings.showPnl)
                }

                Section(store.t(.settingsNotifications)) {
                    Toggle(store.t(.bgFillNotify), isOn: $store.settings.bgFillNotify)
                    Toggle(store.t(.playSoundOnFill), isOn: $store.settings.playSoundOnFill)
                }

                Section {
                    HStack(spacing: 20) {
                        Text(store.t(.termsOfUse))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(DesignTokens.accentTeal)
                        Text(store.t(.privacyPolicy))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(DesignTokens.accentTeal)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .tint(DesignTokens.accentTeal)
            .scrollContentBackground(.hidden)
            .background(DesignTokens.background)
            .navigationTitle(store.t(.settingsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(DesignTokens.textPrimary)
                    }
                }
            }
        }
    }
}
