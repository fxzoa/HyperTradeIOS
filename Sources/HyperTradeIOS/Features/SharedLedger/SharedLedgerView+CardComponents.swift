import SwiftUI

enum LedgerLayout {
    static let cardHorizontalPadding: CGFloat = 6
}

extension SharedLedgerView {
    func usdcText(_ value: Double, maxDecimals: Int = 2) -> String {
        "\(TrimNumberFormatter.formatUSDC(value, maxDecimals: maxDecimals, withSymbol: false)) USDC"
    }

    func sideColor(isLong: Bool) -> Color {
        isLong ? DesignTokens.accentTeal : DesignTokens.accentCoral
    }

    func ledgerTimeText(_ date: Date) -> String {
        TrimNumberFormatter.formatJST(date, includeTime: true)
    }

    func toggleExpanded<ID: Hashable>(_ set: inout Set<ID>, id: ID) {
        withAnimation(.easeInOut(duration: 0.16)) {
            if set.contains(id) {
                _ = set.remove(id)
            } else {
                _ = set.insert(id)
            }
        }
    }

    func collapsedMetric(
        _ title: String,
        _ value: String,
        valueColor: Color = DesignTokens.textPrimary
    ) -> some View {
        metricCell(title, value, valueColor: valueColor)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    func collapsibleLedgerCard<Collapsed: View, Expanded: View>(
        isExpanded: Bool,
        onToggle: @escaping () -> Void,
        @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded
    ) -> some View {
        collapsibleLedgerCard(
            isExpanded: isExpanded,
            onToggle: onToggle,
            collapsed: collapsed,
            expanded: expanded,
            footerLeading: { EmptyView() }
        )
    }

    func collapsibleLedgerCard<Collapsed: View, Expanded: View, Footer: View>(
        isExpanded: Bool,
        onToggle: @escaping () -> Void,
        @ViewBuilder collapsed: () -> Collapsed,
        @ViewBuilder expanded: () -> Expanded,
        @ViewBuilder footerLeading: () -> Footer
    ) -> some View {
        VStack(spacing: 8) {
            Button(action: onToggle) {
                if isExpanded {
                    LazyVGrid(
                        columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                        alignment: .leading,
                        spacing: 10
                    ) {
                        expanded()
                    }
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        collapsed()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .padding(.top, 6)
                    }
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider().background(DesignTokens.border)
                HStack(spacing: 12) {
                    footerLeading()
                    Spacer()
                    Button(action: onToggle) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .tradingCardStyle()
        .padding(.horizontal, LedgerLayout.cardHorizontalPadding)
    }

    func expandAllHeader<ID: Hashable>(
        expanded: Binding<Set<ID>>,
        allIDs: [ID]
    ) -> some View {
        HStack {
            Spacer()
            ledgerExpandToggleButton(isExpandedEmpty: expanded.wrappedValue.isEmpty) {
                if expanded.wrappedValue.isEmpty {
                    expanded.wrappedValue = Set(allIDs)
                } else {
                    expanded.wrappedValue.removeAll()
                }
            }
        }
        .padding(.horizontal, LedgerLayout.cardHorizontalPadding)
    }

    func ledgerExpandToggleButton(isExpandedEmpty: Bool, onToggle: @escaping () -> Void) -> some View {
        Button(isExpandedEmpty ? store.t(.expandAll) : store.t(.collapseAll), action: onToggle)
            .font(.system(size: 12))
            .foregroundStyle(DesignTokens.accentTeal)
    }
}
