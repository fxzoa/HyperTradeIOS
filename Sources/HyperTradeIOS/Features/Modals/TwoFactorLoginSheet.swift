import SwiftUI

private enum LoginFlowStep {
    case connectMenu
    case emailEntry
    case emailOTP
    case totp2FA
    case walletKeychain
}

struct TwoFactorLoginSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss

    @State private var step: LoginFlowStep = .connectMenu

    // Email + 2FA flow state
    @State private var email: String = ""
    @State private var emailCode: String = ""
    @State private var emailToken: String = ""
    @State private var totpCode: String = ""
    @State private var isBusy: Bool = false

    // Keychain Wallet Profile (hl-trade-rs compatible)
    @State private var profileName: String = "Main"
    @State private var walletAddress: String = ""
    @State private var privateKey: String = ""
    @State private var network: HyperliquidNetwork = .mainnet

    @State private var localError: String?
    @State private var localInfo: String?

    var body: some View {
        VStack(spacing: 0) {
            if let localError {
                banner(localError, color: DesignTokens.accentCoral, bg: DesignTokens.accentCoralMuted)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
            } else if let localInfo {
                banner(localInfo, color: DesignTokens.accentTeal, bg: DesignTokens.accentTealMuted)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
            }

            switch step {
            case .connectMenu:
                connectMenuView
            case .emailEntry:
                emailEntryView
            case .emailOTP:
                emailOTPView
            case .totp2FA:
                totp2FAView
            case .walletKeychain:
                walletKeychainView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(DesignTokens.background.ignoresSafeArea())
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

    // MARK: - Step 1: Connect Menu (add3/image copy.png)

    private var connectMenuView: some View {
        VStack(spacing: 18) {
            modalHeader(
                title: connectTitle,
                showBack: false,
                onBack: {}
            )

            if let profile = store.walletProfile {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(DesignTokens.accentTeal)
                        Text("\(profile.name) · \(profile.network.label)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                        Spacer()
                        Text(profile.shortAddress)
                            .font(.system(size: 11))
                            .tabularNumber()
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    HStack(spacing: 10) {
                        Button(manageKeyLabel) {
                            step = .walletKeychain
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.accentTeal)

                        Spacer()

                        Button(store.t(.logout)) {
                            store.unregisterWallet()
                            localInfo = keyRemovedLabel
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.accentCoral)
                    }
                }
                .padding(12)
                .tradingCardStyle()
            }

            Button {
                localError = nil
                localInfo = nil
                step = .emailEntry
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "envelope")
                        .font(.system(size: 16, weight: .medium))
                    Text(emailLoginButtonLabel)
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(DesignTokens.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(DesignTokens.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(DesignTokens.border, lineWidth: 1))
            }

            HStack(spacing: 12) {
                Rectangle().fill(DesignTokens.border).frame(height: 1)
                Text(orLabel)
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.textSecondary)
                Rectangle().fill(DesignTokens.border).frame(height: 1)
            }

            Button {
                localError = nil
                localInfo = nil
                step = .walletKeychain
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 15, weight: .medium))
                    Text(walletConnectButtonLabel)
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(DesignTokens.accentTeal)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(DesignTokens.accentTealMuted)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(DesignTokens.accentTeal.opacity(0.45), lineWidth: 1))
            }

            Text(privyNoticeText)
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, 4)

            Spacer()
        }
        .padding(18)
    }

    // MARK: - Step 2: Privy-style Email Entry (add3/image copy 2.png & 3.png)

    private var emailEntryView: some View {
        VStack(spacing: 22) {
            modalHeader(title: "", showBack: true) {
                localError = nil
                localInfo = nil
                step = .connectMenu
            }

            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(DesignTokens.accentTeal).frame(width: 24, height: 24)
                    Image(systemName: "wave.3.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(DesignTokens.background)
                }
                Text("HyperTrade")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
            }

            Text("Log in or sign up")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(DesignTokens.textPrimary)

            HStack(spacing: 10) {
                Image(systemName: "envelope")
                    .font(.system(size: 15))
                    .foregroundStyle(DesignTokens.textSecondary)

                TextField("your@email.com", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 14))
                    .foregroundStyle(DesignTokens.textPrimary)

                if email.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("Recent")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DesignTokens.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(DesignTokens.surfaceElevated)
                        .clipShape(Capsule())
                } else {
                    Button("Submit") {
                        Task { await handleSendEmailCode() }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DesignTokens.accentTeal)
                    .disabled(isBusy)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(DesignTokens.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(email.isEmpty ? DesignTokens.border : DesignTokens.textPrimary.opacity(0.85), lineWidth: email.isEmpty ? 1 : 1.5)
            )

            Text(privyNoticeText)
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
                .multilineTextAlignment(.center)

            Spacer()

            HStack(spacing: 5) {
                Text("UI modeled on")
                Text("privy.io")
                    .fontWeight(.semibold)
                Text("· Local stub")
            }
            .font(.system(size: 11))
            .foregroundStyle(DesignTokens.textTertiary)
            .padding(.bottom, 12)
        }
        .padding(18)
    }

    // MARK: - Step 3: Email Confirmation Code (add3/image copy 4.png)

    private var emailOTPView: some View {
        VStack(spacing: 20) {
            modalHeader(title: "", showBack: true) {
                localError = nil
                localInfo = nil
                emailCode = ""
                step = .emailEntry
            }

            ZStack {
                Circle()
                    .fill(DesignTokens.surfaceElevated)
                    .frame(width: 56, height: 56)
                Image(systemName: "envelope")
                    .font(.system(size: 24))
                    .foregroundStyle(DesignTokens.textPrimary)
            }

            Text("Enter confirmation code")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(DesignTokens.textPrimary)

            Text("Please check \(email) for a 6-digit code and enter it below.\n(Note: real privy.io email delivery is not available to third-party apps; local stub mode accepts any 6 digits.)")
                .font(.system(size: 12))
                .foregroundStyle(DesignTokens.textSecondary)
                .multilineTextAlignment(.center)

            SixDigitOTPView(code: $emailCode) {
                Task { await handleVerifyEmailCode() }
            }

            HStack(spacing: 4) {
                Text("Didn't get an email?")
                    .foregroundStyle(DesignTokens.textSecondary)
                Button("Resend code") {
                    Task { await handleSendEmailCode() }
                }
                .foregroundStyle(DesignTokens.accentTeal)
                .disabled(isBusy)
            }
            .font(.system(size: 13, weight: .medium))

            Spacer()

            Button("Continue") {
                Task { await handleVerifyEmailCode() }
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(emailCode.count == 6 ? DesignTokens.background : DesignTokens.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(emailCode.count == 6 ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .disabled(emailCode.count != 6 || isBusy)
        }
        .padding(18)
    }

    // MARK: - Step 4: Authenticator 2FA / TOTP (add3/image copy 5.png)

    private var totp2FAView: some View {
        VStack(spacing: 22) {
            modalHeader(title: "", showBack: false, onBack: {})

            Image(systemName: "iphone.gen3")
                .font(.system(size: 40))
                .foregroundStyle(DesignTokens.accentTeal)

            Text("Enter verification code")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(DesignTokens.textPrimary)

            SixDigitOTPView(code: $totpCode) {
                Task { await handleVerifyTotp() }
            }

            Text("To continue, please enter the 6-digit code generated from your authenticator app")
                .font(.system(size: 12))
                .foregroundStyle(DesignTokens.textSecondary)
                .multilineTextAlignment(.center)

            Spacer()

            HStack {
                Button {
                    totpCode = ""
                    step = .connectMenu
                } label: {
                    Text("Cancel")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DesignTokens.accentTeal)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(DesignTokens.accentTeal.opacity(0.65), lineWidth: 1)
                        )
                }

                Spacer()

                Button {
                    Task { await handleVerifyTotp() }
                } label: {
                    Text(store.t(.verifyCode))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(totpCode.count == 6 ? DesignTokens.background : DesignTokens.textSecondary)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(totpCode.count == 6 ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(totpCode.count != 6 || isBusy)
            }
            .padding(.bottom, 10)
        }
        .padding(18)
    }

    // MARK: - Step 5: API / Agent Key (Keychain / REAL)

    private var walletKeychainView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                modalHeader(
                    title: walletConnectButtonLabel,
                    showBack: true,
                    onBack: {
                        privateKey = ""
                        localError = nil
                        localInfo = nil
                        step = .connectMenu
                    }
                )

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
                     ? "※ 秘密鍵は kSecAttrAccessibleWhenUnlockedThisDeviceOnly で iOS Keychain に保存されます（平文保存なし）。出金権限のない API/Agent 鍵のみ登録してください。"
                     : "Stored in iOS Keychain with kSecAttrAccessibleWhenUnlockedThisDeviceOnly (never plaintext). Use a trade-only API/Agent key.")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)

                Button {
                    saveWallet()
                } label: {
                    Text(store.language == .ja ? "Keychain に保存して接続" : "Save to Keychain & Connect")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DesignTokens.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(DesignTokens.accentTeal)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .padding(.top, 6)
            }
            .padding(18)
        }
    }

    // MARK: - Helpers

    private func modalHeader(title: String, showBack: Bool, onBack: @escaping () -> Void) -> some View {
        HStack {
            if showBack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DesignTokens.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(DesignTokens.surfaceInput)
                        .clipShape(Circle())
                }
            } else {
                Spacer().frame(width: 30)
            }

            Spacer()

            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DesignTokens.textPrimary)

            Spacer()

            Button {
                privateKey = ""
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                    .frame(width: 30, height: 30)
                    .background(DesignTokens.surfaceInput)
                    .clipShape(Circle())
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

    // MARK: - Localized Labels

    private var connectTitle: String {
        switch store.language {
        case .ja: return "接続"
        case .zhHans: return "连接"
        case .en: return "Connect"
        }
    }

    private var emailLoginButtonLabel: String {
        switch store.language {
        case .ja: return "メールでログイン"
        case .zhHans: return "使用电子邮件登录"
        case .en: return "Log in with Email"
        }
    }

    private var walletConnectButtonLabel: String {
        switch store.language {
        case .ja: return "API / Agent 鍵で接続 (REAL)"
        case .zhHans: return "使用 API/Agent 密钥连接"
        case .en: return "Connect API / Agent Key (REAL)"
        }
    }

    private var orLabel: String {
        switch store.language {
        case .ja: return "または"
        case .zhHans: return "或"
        case .en: return "or"
        }
    }

    private var manageKeyLabel: String {
        store.language == .ja ? "鍵設定を編集" : "Manage Key"
    }

    private var keyRemovedLabel: String {
        store.language == .ja ? "Keychain から削除しました。" : "Removed from Keychain."
    }

    private var privyNoticeText: String {
        switch store.language {
        case .ja:
            return "※ Hyperliquid 公式のメール確認コードは privy.io 内部フローのため、外部 iOS アプリからは送信できません。REAL 取引は「API / Agent 鍵で接続」をご利用ください。"
        case .zhHans:
            return "※ Hyperliquid 官方邮件验证码由 privy.io 发送，第三方 iOS 应用无法直接调用。实盘交易请使用 API/Agent 密钥连接。"
        case .en:
            return "Hyperliquid's official email code is sent by privy.io and cannot be triggered from third-party iOS apps. Use API / Agent Key for REAL trading."
        }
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
            localInfo = store.language == .ja ? "Keychain に保存して接続しました。" : "Saved to Keychain."
            step = .connectMenu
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
            emailCode = ""
            step = .emailOTP
            localInfo = store.language == .ja
                ? "※ ローカルスタブのため実メールは送信されません（任意の6桁で次へ）。"
                : "Local stub mode: no real email is sent (enter any 6 digits)."
        } catch {
            localError = error.localizedDescription
        }
    }

    private func handleVerifyEmailCode() async {
        guard emailCode.count == 6 else { return }
        localError = nil
        localInfo = nil
        isBusy = true
        defer { isBusy = false }
        do {
            emailToken = try await store.verifyEmailLoginCode(email: email, code: emailCode)
            totpCode = ""
            step = .totp2FA
        } catch {
            localError = error.localizedDescription
        }
    }

    private func handleVerifyTotp() async {
        guard totpCode.count == 6 else { return }
        localError = nil
        localInfo = nil
        isBusy = true
        defer { isBusy = false }
        do {
            try await store.completeTwoFactorLogin(email: email, emailToken: emailToken, totpCode: totpCode)
            dismiss()
        } catch {
            localError = error.localizedDescription
        }
    }
}

private struct SixDigitOTPView: View {
    @Binding var code: String
    var onComplete: () -> Void
    @FocusState private var isFocused: Bool

    private var digits: [String] {
        let chars = Array(code.prefix(6)).map(String.init)
        return (0..<6).map { i in i < chars.count ? chars[i] : "" }
    }

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($isFocused)
                .opacity(0.01)
                .onChange(of: code) { _, newValue in
                    let filtered = String(newValue.filter(\.isNumber).prefix(6))
                    if filtered != newValue {
                        code = filtered
                    }
                    if filtered.count == 6 {
                        onComplete()
                    }
                }

            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { idx in
                    let active = (idx == min(code.count, 5)) && isFocused
                    Text(digits[idx])
                        .font(.system(size: 20, weight: .bold))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(DesignTokens.surfaceInput)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(active ? DesignTokens.textPrimary : DesignTokens.border, lineWidth: active ? 1.8 : 1)
                        )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isFocused = true
            }
        }
        .onAppear {
            isFocused = true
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
