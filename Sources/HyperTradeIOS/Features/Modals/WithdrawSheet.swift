import SwiftUI

private struct WithdrawAssetConfig {
    let networkName: String
    let addressPlaceholder: String
    let minAmount: Double
    let minAmountLabel: String
    let feeLabel: String
    let etaLabel: String
    let providerNotice: String
    let amountDecimals: Int
}

enum WithdrawAsset: String, CaseIterable, Identifiable {
    case usdc = "USDC"
    case sol = "SOL"

    var id: String { rawValue }

    private var config: WithdrawAssetConfig {
        switch self {
        case .usdc:
            return WithdrawAssetConfig(
                networkName: "Arbitrum",
                addressPlaceholder: "0x...",
                minAmount: 0.40,
                minAmountLabel: "Min $0.40",
                feeLabel: "-",
                etaLabel: "~20s",
                providerNotice: "Powered by Across. Pending withdrawals appear after Across API confirms the transfer.",
                amountDecimals: 2
            )
        case .sol:
            return WithdrawAssetConfig(
                networkName: "Solana",
                addressPlaceholder: "Solana address",
                minAmount: 0.12,
                minAmountLabel: "Min 0.12 SOL",
                feeLabel: "~0.000008 SOL (< $0.01)",
                etaLabel: "~4m",
                providerNotice: "Powered by Unit. Pending withdrawals appear after Unit API confirms the transfer.",
                amountDecimals: 4
            )
        }
    }

    var networkName: String { config.networkName }
    var addressPlaceholder: String { config.addressPlaceholder }
    var minAmount: Double { config.minAmount }
    var minAmountLabel: String { config.minAmountLabel }
    var feeLabel: String { config.feeLabel }
    var etaLabel: String { config.etaLabel }
    var providerNotice: String { config.providerNotice }

    func formatAmount(_ value: Double) -> String {
        String(format: "%.\(config.amountDecimals)f", value)
    }

    func isValidAddress(_ address: String) -> Bool {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .usdc:
            return trimmed.hasPrefix("0x") && trimmed.count == 42
        case .sol:
            return !trimmed.hasPrefix("0x") && trimmed.count >= 32 && trimmed.count <= 44
        }
    }
}

struct WithdrawSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedAsset: WithdrawAsset = .usdc
    @State private var amountText: String = ""
    @State private var addressText: String = ""
    @State private var submittedMessage: String?

    private var availableBalance: Double {
        switch selectedAsset {
        case .usdc:
            return store.account.availableUSDC
        case .sol:
            return store.balances.first(where: { $0.asset == "SOL" })?.total ?? 0.0
        }
    }

    private var parsedAmount: Double {
        Double(amountText) ?? 0
    }

    private var isFormValid: Bool {
        parsedAmount >= selectedAsset.minAmount
            && parsedAmount <= availableBalance
            && selectedAsset.isValidAddress(addressText)
    }

    private var ctaTitle: String {
        if addressText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return store.language == .ja ? "受取アドレスを入力" : (store.language == .zhHans ? "请输入收款地址" : "Enter Recipient Address")
        }
        if !selectedAsset.isValidAddress(addressText) {
            return store.language == .ja ? "無効なアドレス形式" : (store.language == .zhHans ? "地址格式无效" : "Invalid Address")
        }
        if parsedAmount < selectedAsset.minAmount {
            return selectedAsset.minAmountLabel
        }
        return store.t(.withdraw)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Asset + Network selectors (only USDC/Arbitrum and SOL/Solana)
                    HStack(spacing: 10) {
                        Menu {
                            ForEach(WithdrawAsset.allCases) { asset in
                                Button {
                                    selectedAsset = asset
                                    amountText = ""
                                    addressText = ""
                                    submittedMessage = nil
                                } label: {
                                    HStack {
                                        Text("\(asset.rawValue) (\(asset.networkName))")
                                        if selectedAsset == asset {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            selectorBox(title: selectedAsset.rawValue, showChevron: true)
                        }
                        .frame(maxWidth: .infinity)

                        Text("·")
                            .foregroundStyle(DesignTokens.textSecondary)

                        selectorBox(title: selectedAsset.networkName, showChevron: false)
                            .frame(maxWidth: .infinity)
                    }

                    // Amount header + input + MAX
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(store.t(.quantity))
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.textSecondary)
                            Spacer()
                            Text(selectedAsset.minAmountLabel)
                                .font(.system(size: 11))
                                .foregroundStyle(DesignTokens.textSecondary)
                        }

                        HStack {
                            TextField(store.t(.quantity), text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 14))
                                .tabularNumber()
                                .foregroundStyle(DesignTokens.textPrimary)

                            Button {
                                amountText = selectedAsset.formatAmount(availableBalance)
                            } label: {
                                Text("MAX: \(selectedAsset.formatAmount(availableBalance)) \(selectedAsset.rawValue)")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(DesignTokens.accentTeal)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(DesignTokens.surfaceInput)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))
                    }

                    // Address input
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.language == .ja ? "受取アドレス" : (store.language == .zhHans ? "收款地址" : "Recipient Address"))
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.textSecondary)

                        TextField(selectedAsset.addressPlaceholder, text: $addressText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(DesignTokens.surfaceInput)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))
                    }

                    // Summary card
                    VStack(spacing: 10) {
                        summaryRow(
                            store.language == .ja ? "受取内容" : (store.language == .zhHans ? "您将收到" : "You Receive"),
                            "\(parsedAmount > 0 ? amountText : "-") \(selectedAsset.rawValue) (\(selectedAsset.networkName))"
                        )
                        summaryRow(store.t(.fee), selectedAsset.feeLabel)
                        summaryRow(
                            store.language == .ja ? "処理時間" : (store.language == .zhHans ? "处理时间" : "Est. Time"),
                            selectedAsset.etaLabel
                        )
                    }
                    .padding(12)
                    .tradingCardStyle()

                    if let msg = submittedMessage {
                        Text(msg)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DesignTokens.accentTeal)
                            .padding(.horizontal, 4)
                    }

                    // Primary CTA
                    Button {
                        guard isFormValid else { return }
                        submittedMessage = "\(parsedAmount) \(selectedAsset.rawValue) → \(selectedAsset.networkName) queued (demo)"
                    } label: {
                        Text(ctaTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(isFormValid ? Color.white : DesignTokens.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(isFormValid ? DesignTokens.accentTeal : DesignTokens.disabledCTA)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(!isFormValid)

                    Text(selectedAsset.providerNotice)
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle("\(store.t(.withdraw)) \(selectedAsset.rawValue) → \(selectedAsset.networkName)")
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

    private func selectorBox(title: String, showChevron: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DesignTokens.textPrimary)
            Spacer()
            if showChevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(DesignTokens.surfaceInput)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.border, lineWidth: 1))
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .tabularNumber()
                .foregroundStyle(DesignTokens.textPrimary)
        }
    }
}
