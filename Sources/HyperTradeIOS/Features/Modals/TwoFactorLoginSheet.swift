import SwiftUI

struct TwoFactorLoginSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss

    @State private var method: TwoFAMethod = .googleAuthenticator
    @State private var email: String = "you@example.com"
    @State private var code: String = ""
    @State private var codeSent: Bool = false
    @FocusState private var isCodeFocused: Bool

    private var codeDigits: [String] {
        let chars = Array(code.prefix(6)).map(String.init)
        return (0..<6).map { i in i < chars.count ? chars[i] : "" }
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DesignTokens.textPrimary)
                        .padding(8)
                        .background(DesignTokens.surfaceInput)
                        .clipShape(Circle())
                }
            }

            if let session = store.authSession {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(DesignTokens.accentTeal)
                Text(session.email)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Text(session.method == .email ? store.t(.methodEmail) : store.t(.methodAuthenticator))
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.textSecondary)

                Button {
                    store.signOut()
                    dismiss()
                } label: {
                    Text(store.t(.logout))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DesignTokens.accentCoral)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(DesignTokens.accentCoralMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Spacer()
            } else {
                Image(systemName: method == .email ? "envelope.badge.shield.half.filled" : "iphone.gen3")
                    .font(.system(size: 34))
                    .foregroundStyle(DesignTokens.accentTeal)

                Text(store.t(.twoFATitle))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)

                // Method selector (Email / Google Authenticator)
                Picker("", selection: $method) {
                    Text(store.t(.methodEmail)).tag(TwoFAMethod.email)
                    Text(store.t(.methodAuthenticator)).tag(TwoFAMethod.googleAuthenticator)
                }
                .pickerStyle(.segmented)

                // Email field
                HStack(spacing: 8) {
                    TextField(store.t(.emailPlaceholder), text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.textPrimary)
                    if method == .email {
                        Button(store.t(.sendCode)) {
                            codeSent = true
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DesignTokens.accentTeal)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(DesignTokens.surfaceInput)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))

                // 6-digit OTP boxes backed by hidden TextField
                ZStack {
                    TextField("", text: $code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .focused($isCodeFocused)
                        .opacity(0.01)
                        .onChange(of: code) { _, newValue in
                            let filtered = newValue.filter(\.isNumber)
                            code = String(filtered.prefix(6))
                        }

                    HStack(spacing: 8) {
                        ForEach(0..<6, id: \.self) { idx in
                            let isActive = idx == code.count && isCodeFocused
                            Text(codeDigits[idx])
                                .font(.system(size: 20, weight: .bold))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(DesignTokens.surfaceInput)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(isActive ? DesignTokens.textPrimary : DesignTokens.border, lineWidth: isActive ? 1.5 : 1)
                                )
                        }
                    }
                    .onTapGesture {
                        isCodeFocused = true
                    }
                }

                Text(method == .email ? store.t(.twoFAEmailSubtitle) : store.t(.twoFAGoogleSubtitle))
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .multilineTextAlignment(.center)

                HStack(spacing: 12) {
                    Button {
                        dismiss()
                    } label: {
                        Text(store.t(.cancel))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DesignTokens.accentTeal)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(DesignTokens.accentTeal, lineWidth: 1)
                            )
                    }

                    Button {
                        if store.signInWith2FA(email: email, method: method, code: code) {
                            dismiss()
                        }
                    } label: {
                        Text(store.t(.verifyCode))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(code.count == 6 ? DesignTokens.background : DesignTokens.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(code.count == 6 ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(code.count != 6)
                }

                Spacer()
            }
        }
        .padding(16)
        .background(DesignTokens.background.ignoresSafeArea())
        .onAppear {
            isCodeFocused = true
        }
    }
}
