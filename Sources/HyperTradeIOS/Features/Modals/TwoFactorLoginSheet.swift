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
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                Spacer()
                                Text(profile.shortAddress)
                                    .font(.system(size: 11))
                                    .tabularNumber()
                                    .foregroundStyle(DesignTokens.textSecondary)
                            }
                            Text(profile.walletAddress)
                                .font(.system(size: 11))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textSecondary)

                            Button {
                                store.unregisterWallet()
                                localError = nil
                                localInfo = store.language == .ja ? "Keychain から削除しました。" : "Removed from Keychain."
                            } label: {
                                Text(store.t(.logout))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(DesignTokens.accentCoral)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(DesignTokens.accentCoralMuted)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(12)
                        .tradingCardStyle()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.language == .ja ? "プロファイル名" : "Profile Name")
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.textSecondary)
                        TextField("Main", text: $profileName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputBoxStyle()

                        Text(store.language == .ja ? "マスターウォレットアドレス (0x...)" : "Master Wallet Address (0x...)")
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.textSecondary)
                        TextField("0x...", text: $walletAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputBoxStyle()

                        Text(store.language == .ja ? "API / Agent 秘密鍵 (Keychain 保存)" : "API / Agent Private Key (Keychain)")
                            .font(.system(size: 12))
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

                        Text(store.language == .ja
                             ? "※ 秘密鍵は iOS Keychain (kSecAttrAccessibleWhenUnlockedThisDeviceOnly) に暗号化保存されます。平文保存はしません。出金権限のない API/Agent 鍵のみ登録してください。"
                             : "Stored in iOS Keychain with kSecAttrAccessibleWhenUnlockedThisDeviceOnly (never plaintext). Only register a trade-only API/Agent key.")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)

                        Button {
                            saveWallet()
                        } label: {
                            Text(store.language == .ja ? "Keychain に保存して接続" : "Save to Keychain & Connect")
                                .font(.system(size: 14, weight: .bold))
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
                .padding(12)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(store.language == .ja ? "API / Agent 鍵 (REAL)" : "API / Agent Key (REAL)")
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
        }
    }

    private func banner(_ text: String, color: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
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
            .font(.system(size: 13))
            .foregroundStyle(DesignTokens.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))
    }
}
