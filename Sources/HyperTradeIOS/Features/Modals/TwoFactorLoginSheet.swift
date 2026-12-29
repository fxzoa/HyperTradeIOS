import SwiftUI

private enum LoginPanelMode: String, CaseIterable, Identifiable {
    case walletKeychain
    case emailTwoFactor

    var id: String { rawValue }
}

private enum EmailTwoFAStep {
    case enterEmail
    case enterEmailCode
    case enterTotpCode
}

struct TwoFactorLoginSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss

    @State private var panelMode: LoginPanelMode = .walletKeychain

    // Keychain Wallet Profile (aligned with hl-trade-rs)
    @State private var profileName: String = "Main"
    @State private var walletAddress: String = ""
    @State private var privateKey: String = ""
    @State private var network: HyperliquidNetwork = .mainnet

    // 2-step Email -> 6-digit email OTP -> 6-digit Google Auth TOTP
    @State private var emailStep: EmailTwoFAStep = .enterEmail
    @State private var email: String = ""
    @State private var emailCode: String = ""
    @State private var emailToken: String = ""
    @State private var totpCode: String = ""

    @State private var localError: String?
    @State private var localInfo: String?
    @State private var isBusy: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("", selection: $panelMode) {
                        Text(store.language == .ja ? "API/Agent 鍵 (REAL)" : "API/Agent Key (REAL)")
                            .tag(LoginPanelMode.walletKeychain)
                        Text(store.language == .ja ? "メール + 2FA" : "Email + 2FA")
                            .tag(LoginPanelMode.emailTwoFactor)
                    }
                    .pickerStyle(.segmented)

                    if let localError {
                        banner(localError, color: DesignTokens.accentCoral, bg: DesignTokens.accentCoralMuted)
                    } else if let localInfo {
                        banner(localInfo, color: DesignTokens.accentTeal, bg: DesignTokens.accentTealMuted)
                    }

                    if panelMode == .walletKeychain {
                        walletKeychainSection
                    } else {
                        emailTwoFactorSection
                    }
                }
                .padding(16)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(store.t(.login))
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
                if let session = store.authSession {
                    email = session.email
                }
            }
        }
    }

    // MARK: - Keychain Wallet Section (hl-trade-rs compatible)

    private var walletKeychainSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let profile = store.walletProfile {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(DesignTokens.accentTeal)
                        Text("\(profile.name) · \(profile.network.label)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                    }
                    Text(profile.walletAddress)
                        .font(.system(size: 11))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textSecondary)
                    Text(store.language == .ja
                         ? "API/Agent 秘密鍵は iOS Keychain に暗号化保存されています（平文保存なし）。"
                         : "API/Agent private key is stored inside iOS Keychain (never plaintext).")
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.accentTeal)

                    Button {
                        store.unregisterWallet()
                        localError = nil
                        localInfo = store.language == .ja ? "Keychain から削除しました。" : "Removed from Keychain."
                    } label: {
                        Text(store.t(.logout))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.accentCoral)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(DesignTokens.accentCoralMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.top, 4)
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
                     ? "※ 秘密鍵は kSecAttrAccessibleWhenUnlockedThisDeviceOnly で Keychain に保存されます。出金権限のない API/Agent ウォレット鍵のみ登録してください。"
                     : "Stored with kSecAttrAccessibleWhenUnlockedThisDeviceOnly. Only register a trade-only API/Agent key.")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)

                Button {
                    saveWallet()
                } label: {
                    Text(store.language == .ja ? "Keychain に保存して接続" : "Save to Keychain & Connect")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DesignTokens.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(DesignTokens.accentTeal)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .padding(.top, 6)
            }
        }
    }

    // MARK: - 2-Step Email OTP -> Google Auth TOTP Section

    private var emailTwoFactorSection: some View {
        VStack(spacing: 14) {
            if let session = store.authSession {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(DesignTokens.accentTeal)
                Text(session.email)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Text(session.isLiveConnected ? "LIVE" : "LOCAL SESSION (API 未接続)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(session.isLiveConnected ? DesignTokens.accentTeal : DesignTokens.accentAmber)

                Button {
                    store.signOut()
                    emailStep = .enterEmail
                    emailCode = ""
                    emailToken = ""
                    totpCode = ""
                    localInfo = nil
                } label: {
                    Text(store.t(.logout))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DesignTokens.accentCoral)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(DesignTokens.accentCoralMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            } else {
                stepIndicator

                switch emailStep {
                case .enterEmail:
                    TextField(store.t(.emailPlaceholder), text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .inputBoxStyle()

                    Button {
                        Task { await handleSendEmailCode() }
                    } label: {
                        Text(store.t(.sendCode))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DesignTokens.background)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(DesignTokens.accentTeal)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(isBusy)

                case .enterEmailCode:
                    Text(store.t(.twoFAEmailSubtitle))
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.textSecondary)
                        .multilineTextAlignment(.center)

                    TextField("6-digit Email Code", text: $emailCode)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .inputBoxStyle()
                        .onChange(of: emailCode) { _, val in
                            emailCode = String(val.filter(\.isNumber).prefix(6))
                        }

                    HStack(spacing: 10) {
                        Button(store.t(.cancel)) {
                            emailStep = .enterEmail
                            emailCode = ""
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))

                        Button(store.language == .ja ? "メール認証 → 次へ" : "Verify Email → Next") {
                            Task { await handleVerifyEmailCode() }
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(emailCode.count == 6 ? DesignTokens.background : DesignTokens.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(emailCode.count == 6 ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .disabled(emailCode.count != 6 || isBusy)
                    }

                case .enterTotpCode:
                    Text(store.t(.twoFAGoogleSubtitle))
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.textSecondary)
                        .multilineTextAlignment(.center)

                    TextField("6-digit Google Auth Code", text: $totpCode)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .inputBoxStyle()
                        .onChange(of: totpCode) { _, val in
                            totpCode = String(val.filter(\.isNumber).prefix(6))
                        }

                    Button {
                        Task { await handleVerifyTotp() }
                    } label: {
                        Text(store.t(.verifyCode))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(totpCode.count == 6 ? DesignTokens.background : DesignTokens.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(totpCode.count == 6 ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(totpCode.count != 6 || isBusy)
                }

                Text(store.language == .ja
                     ? "※ Hyperliquid 公式のメール/2FA は Privy 内部 API のため外部アプリから直接呼べません。実取引は「API/Agent 鍵 (REAL)」タブをご利用ください。"
                     : "Hyperliquid web Email/2FA uses Privy internal APIs. Use the API/Agent Key tab for live trading.")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var stepIndicator: some View {
        HStack(spacing: 8) {
            stepBadge("1. Email", active: emailStep == .enterEmail)
            stepBadge("2. Code", active: emailStep == .enterEmailCode)
            stepBadge("3. 2FA", active: emailStep == .enterTotpCode)
        }
    }

    private func stepBadge(_ title: String, active: Bool) -> some View {
        Text(title)
            .font(.system(size: 11, weight: active ? .bold : .medium))
            .foregroundStyle(active ? DesignTokens.accentTeal : DesignTokens.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(active ? DesignTokens.accentTealMuted : DesignTokens.surfaceInput)
            .clipShape(Capsule())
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

    // MARK: - Actions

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
            localInfo = store.language == .ja ? "Keychain に保存しました。" : "Saved to Keychain."
        } catch {
            localError = error.localizedDescription
        }
    }

    private func handleSendEmailCode() async {
        localError = nil
        localInfo = nil
        isBusy = true
        defer { isBusy = false }
        do {
            try await store.sendEmailLoginCode(to: email)
            emailStep = .enterEmailCode
            localInfo = store.language == .ja ? "確認コードを送信しました（スタブ）。" : "Verification code sent (stub)."
        } catch {
            localError = error.localizedDescription
        }
    }

    private func handleVerifyEmailCode() async {
        localError = nil
        localInfo = nil
        isBusy = true
        defer { isBusy = false }
        do {
            emailToken = try await store.verifyEmailLoginCode(email: email, code: emailCode)
            emailStep = .enterTotpCode
            localInfo = store.language == .ja ? "メール認証完了。Google Auth の6桁コードを入力してください。" : "Email verified. Enter Google Authenticator 6-digit code."
        } catch {
            localError = error.localizedDescription
        }
    }

    private func handleVerifyTotp() async {
        localError = nil
        localInfo = nil
        isBusy = true
        defer { isBusy = false }
        do {
            try await store.completeTwoFactorLogin(email: email, emailToken: emailToken, totpCode: totpCode)
            localInfo = store.language == .ja ? "ログイン成功。" : "Signed in."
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
