import SwiftUI

enum MarketSubTab: Hashable {
    case chart, orderBook, funding
}

struct MarketsView: View {
    @Bindable var store: TradingStore
    var onTapPair: () -> Void = {}
    @State private var subTab: MarketSubTab = .chart

    var body: some View {
        ScrollView {
            VStack(spacing: 1) {
                PairHeaderView(store: store, showStatsButton: true, onTapPair: onTapPair)

                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        tabButton(.chart, store.t(.subChart))
                        tabButton(.orderBook, store.t(.subOrderBook))
                        tabButton(.funding, store.t(.subFunding))
                        Spacer()
                    }
                    .padding(.horizontal, 6)

                    switch subTab {
                    case .chart:
                        CandlestickChartCard(store: store)
                            .padding(.horizontal, 6)
                    case .funding:
                        FundingChartCard(store: store, points: store.fundingPoints)
                            .padding(.horizontal, 6)
                    case .orderBook:
                        CompactBookCard(store: store)
                            .padding(.horizontal, 6)
                    }
                }

                SharedLedgerView(store: store)
                    .padding(.bottom, 10)
            }
        }
    }

    private func tabButton(_ tab: MarketSubTab, _ title: String) -> some View {
        let isSelected = (subTab == tab)
        return Button {
            subTab = tab
        } label: {
            VStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? DesignTokens.accentTeal : DesignTokens.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                Rectangle()
                    .fill(isSelected ? DesignTokens.accentTeal : .clear)
                    .frame(height: 2)
            }
            .background(isSelected ? DesignTokens.accentTealMuted : .clear)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6))
        }
        .buttonStyle(.plain)
    }
}
