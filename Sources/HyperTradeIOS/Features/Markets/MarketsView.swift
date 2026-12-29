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
            VStack(spacing: 5) {
                PairHeaderView(store: store, showStatsButton: true, onTapPair: onTapPair)

                HStack(spacing: 14) {
                    tabButton(.chart, store.t(.subChart))
                    tabButton(.orderBook, store.t(.subOrderBook))
                    tabButton(.funding, store.t(.subFunding))
                    Spacer()
                }
                .padding(.horizontal, 8)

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

                SharedLedgerView(store: store)
                    .padding(.bottom, 10)
            }
        }
    }

    private func tabButton(_ tab: MarketSubTab, _ title: String) -> some View {
        Button {
            subTab = tab
        } label: {
            VStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13, weight: subTab == tab ? .semibold : .regular))
                    .foregroundStyle(subTab == tab ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                Rectangle()
                    .fill(subTab == tab ? DesignTokens.accentTeal : .clear)
                    .frame(height: 2)
            }
        }
    }
}
