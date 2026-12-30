import SwiftUI

struct TwoFactorLoginSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss

    @State private var profileName: String = "Main"
    @State private var walletAddress: String = ""
    @State private var privateKey: String = ""
    @State private var network: HyperliquidNetwork = .mainnet
    @State private var localError: String?
    @State private var localInfo: String?
    @State private var showLogoutConfirm: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let localError {
                        banner(localError, color: DesignTokens.accentCoral, bg: DesignTokens.accentCoralMuted)
                    } else if let localInfo {
                        banner(localInfo, color: DesignTokens.accentTeal, bg: DesignTokens.accentTealMuted)
                    }

                    if let profile = store.walletProfile {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "lock.shield.fill")
                                    .foregroundStyle(DesignTokens.accentTeal)
                                Text("\(profile.name) · \(profile.network.label)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                Spacer()
                                Text(profile.shortAddress)
                                    .font(.system(size: 12))
                                    .tabularNumber()
                                    .foregroundStyle(DesignTokens.textSecondary)
                            }
                            Text(profile.walletAddress)
                                .font(.system(size: 12))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textSecondary)

                            Button {
                                showLogoutConfirm = true
                            } label: {
                                Text(store.t(.logout))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(DesignTokens.accentCoral)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(DesignTokens.accentCoralMuted)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(12)
                        .tradingCardStyle()
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                        Text(store.t(.profileName))
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.textSecondary)
                        TextField("Main", text: $profileName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputBoxStyle()

                        Text(store.t(.masterWalletAddress))
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.textSecondary)
                        TextField("0x...", text: $walletAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputBoxStyle()

                        Text(store.t(.apiAgentPrivateKey))
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.textSecondary)
                        SecureField("0x... (64 hex chars)", text: $privateKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputBoxStyle()

                        Picker("Network", selection: $network) {
                            ForEach(HyperliquidNetwork.allCases) { net in
                                Text(net.label).tag(net)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(store.t(.apiAgentKeyNotice))
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.textSecondary)

                        Button {
                            saveWallet()
                        } label: {
                            Text(store.t(.saveToKeychainAndConnect))
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(DesignTokens.background)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(DesignTokens.accentTeal)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .padding(.top, 4)
                    }
                    .padding(12)
                    .tradingCardStyle()
                    }
                }
                .padding(12)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(store.t(.apiAgentKeyTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        privateKey = ""
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(DesignTokens.textPrimary)
                    }
                }
            }
            .onAppear {
                if let existing = store.walletProfile {
                    profileName = existing.name
                    walletAddress = existing.walletAddress
                    network = existing.network
                }
            }
            .alert(store.t(.logout), isPresented: $showLogoutConfirm) {
                Button(store.t(.logout), role: .destructive) {
                    store.unregisterWallet()
                    localError = nil
                    localInfo = store.t(.walletRemovedFromKeychain)
                }
                Button(store.t(.cancel), role: .cancel) {}
            } message: {
                if let profile = store.walletProfile {
                    Text("\(profile.name) (\(profile.shortAddress))")
                }
            }
        }
    }

    private func banner(_ text: String, color: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func saveWallet() {
        localError = nil
        localInfo = nil
        do {
            try store.registerWallet(
                name: profileName,
                address: walletAddress,
                privateKey: privateKey,
                network: network
            )
            privateKey = ""
            dismiss()
        } catch {
            localError = error.localizedDescription
        }
    }
}

private extension View {
    func inputBoxStyle() -> some View {
        self
            .font(.system(size: 14))
            .foregroundStyle(DesignTokens.textPrimary)
            .tradingInputFieldStyle(horizontalPadding: 12, verticalPadding: 10, cornerRadius: 8)
    }
}
