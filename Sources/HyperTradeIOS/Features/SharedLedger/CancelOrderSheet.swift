import SwiftUI

/// What a cancel button asks to cancel.
enum CancelRequest: Identifiable, Equatable {
    case order(UUID)
    case all

    var id: String {
        switch self {
        case .order(let id): return id.uuidString
        case .all: return "all"
        }
    }
}

/// Text shown for an open order, shared by the ledger list and the cancel confirmation.
struct OpenOrderText {
    let type: String
    let direction: String
    let price: String
    let trigger: String
    let size: String
    let value: String
    let time: String
    let reduceOnly: String

    init(_ order: OpenOrder) {
        type = order.orderTypeLabel ?? order.type.rawValue.capitalized
        direction = order.side.isLong ? "Long" : "Short"
        price = TrimNumberFormatter.formatFiveDigitPrice(order.price)
        trigger = order.triggerPrice.map { TrimNumberFormatter.formatFiveDigitPrice($0) } ?? "N/A"
        // A position-wide stop reports size 0, which is not "nothing".
        size = order.size > 0 ? TrimNumberFormatter.formatSizeGrouped(order.size, maxDecimals: 5) : "—"
        value = order.size > 0
            ? "\(TrimNumberFormatter.formatUSDC(order.price * order.size, withSymbol: false)) USDC"
            : "—"
        time = TrimNumberFormatter.formatJST(order.createdAt, includeTime: true)
        reduceOnly = order.reduceOnly ? "Yes" : "No"
    }
}

/// Lists exactly what would be canceled. The orders are read from the store while the sheet is
/// open, so one that fills or disappears meanwhile drops out of the list.
struct CancelOrderSheet: View {
    @Bindable var store: TradingStore
    let request: CancelRequest
    @Environment(\.dismiss) private var dismiss

    private var targets: [OpenOrder] {
        switch request {
        case .order(let id): return store.openOrders.filter { $0.id == id }
        case .all: return store.openOrders
        }
    }

    private var message: String {
        if targets.isEmpty { return store.t(.orderGone) }
        switch request {
        case .order: return store.t(.confirmCancelBody)
        case .all: return String(format: store.t(.confirmCancelAllBody), targets.count)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(targets.isEmpty ? DesignTokens.accentCoral : DesignTokens.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if store.isRealMode, let network = store.walletProfile?.network {
                        row("Network", network.label)
                            .padding(.horizontal, 12)
                    }

                    ForEach(targets) { order in
                        orderCard(order)
                    }
                }
                .padding(14)
            }
            .safeAreaInset(edge: .bottom) {
                SheetPrimaryButton(
                    title: request == .all ? store.t(.cancelAll) : store.t(.confirmCancelAction),
                    isEnabled: !targets.isEmpty && !store.isSubmitting,
                    tint: DesignTokens.accentCoral
                ) {
                    confirm()
                    dismiss()
                }
                .padding(14)
                .background(DesignTokens.background)
            }
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(request == .all ? store.t(.confirmCancelAllTitle) : store.t(.confirmCancelTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(store.t(.back)) { dismiss() }
                        .foregroundStyle(DesignTokens.textSecondary)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func confirm() {
        switch request {
        case .order(let id): store.cancelOrder(id: id)
        case .all: store.cancelAllOrders()
        }
    }

    private func orderCard(_ order: OpenOrder) -> some View {
        let text = OpenOrderText(order)
        let sideColor = order.side.isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral

        return VStack(spacing: 6) {
            row(store.t(.market), "\(order.baseAsset) · \(text.direction)", color: sideColor)
            row(store.t(.filterType), text.type)
            row(store.t(.obPrice), text.price)
            if order.triggerPrice != nil {
                row(store.t(.trigger), text.trigger)
            }
            row(store.t(.quantity), text.size)
            row(store.t(.orderValue), text.value)
            row(store.t(.reduceOnly), text.reduceOnly)
            row(store.t(.time), text.time)
        }
        .padding(12)
        .tradingCardStyle()
    }

    private func row(_ label: String, _ value: String, color: Color = DesignTokens.textPrimary) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(color)
                .tabularNumber()
        }
        .font(.system(size: 13))
    }
}
