import SwiftUI

struct PairSelectorSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""

    private enum Layout {
        static let favoriteColumnWidth: CGFloat = 24
        static let volumeColumnWidth: CGFloat = 86
        static let priceColumnWidth: CGFloat = 96
        static let columnSpacing: CGFloat = 6
        static let rowHorizontalPadding: CGFloat = 12
        static let allCategory = "All"
        static let favoritesCategory = "Favorites"
    }

    private let categories = CoinCategoryCatalog.orderedCategories

    private var filteredMarkets: [MarketTicker] {
        let filtered = store.markets.filter { market in
            let matchesQuery = query.trimmingCharacters(in: .whitespaces).isEmpty
                || market.symbol.localizedCaseInsensitiveContains(query)
                || market.baseAsset.localizedCaseInsensitiveContains(query)
            let matchesCategory: Bool
            let activeCategory = categories.contains(store.marketSelectedCategory) ? store.marketSelectedCategory : Layout.allCategory
            switch activeCategory {
            case Layout.favoritesCategory: matchesCategory = market.isFavorite
            case Layout.allCategory: matchesCategory = true
            default: matchesCategory = market.category == activeCategory
            }
            return matchesQuery && matchesCategory
        }
        return filtered.sorted { lhs, rhs in
            let ascending: Bool
            switch store.marketSortColumn {
            case .market:
                if lhs.symbol == rhs.symbol { return false }
                ascending = lhs.symbol.localizedCaseInsensitiveCompare(rhs.symbol) == .orderedAscending
            case .volume:
                if lhs.volume24hUSDC == rhs.volume24hUSDC { return lhs.symbol < rhs.symbol }
                ascending = lhs.volume24hUSDC < rhs.volume24hUSDC
            case .openInterest:
                if lhs.openInterestUSDC == rhs.openInterestUSDC { return lhs.symbol < rhs.symbol }
                ascending = lhs.openInterestUSDC < rhs.openInterestUSDC
            case .lastPrice:
                if lhs.markPrice == rhs.markPrice { return lhs.symbol < rhs.symbol }
                ascending = lhs.markPrice < rhs.markPrice
            case .change24h:
                if lhs.change24hPercent == rhs.change24hPercent { return lhs.symbol < rhs.symbol }
                ascending = lhs.change24hPercent < rhs.change24hPercent
            }
            return store.marketSortAscending ? ascending : !ascending
        }
    }

    private func toggleSort(_ column: MarketSortColumn) {
        if store.marketSortColumn == column {
            store.marketSortAscending.toggle()
        } else {
            store.marketSortColumn = column
            store.marketSortAscending = (column == .market)
        }
    }

    private func sortHeaderButton(_ title: String, column: MarketSortColumn) -> some View {
        let isActive = (store.marketSortColumn == column)
        let iconName = isActive ? (store.marketSortAscending ? "chevron.up" : "chevron.down") : "chevron.up.chevron.down"
        return Button {
            toggleSort(column)
        } label: {
            HStack(spacing: 2) {
                Text(title)
                    .fontWeight(isActive ? .semibold : .regular)
                    .foregroundStyle(isActive ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                Image(systemName: iconName)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isActive ? DesignTokens.accentTeal : DesignTokens.textTertiary)
            }
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                searchBar
                categoryTabs
                sortHeader

                Divider().background(DesignTokens.border)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredMarkets) { market in
                            marketRow(market)
                            Divider().background(DesignTokens.border)
                        }
                    }
                }
            }
            .padding(.top, 8)
            .background(DesignTokens.background.ignoresSafeArea())
            .navigationTitle(store.t(.market))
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

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(DesignTokens.textSecondary)
            TextField(store.t(.searchPair), text: $query)
                .foregroundStyle(DesignTokens.textPrimary)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(DesignTokens.surfaceInput)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 12)
    }

    private func categoryLabel(_ category: String) -> String {
        switch category {
        case Layout.allCategory: return store.t(.allMarkets)
        case Layout.favoritesCategory: return store.t(.favorites)
        default: return category
        }
    }

    private var categoryTabs: some View {
        let activeCategory = categories.contains(store.marketSelectedCategory) ? store.marketSelectedCategory : Layout.allCategory
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(categories, id: \.self) { cat in
                    Button {
                        store.marketSelectedCategory = cat
                    } label: {
                        VStack(spacing: 4) {
                            Text(categoryLabel(cat))
                                .font(.system(size: 16, weight: activeCategory == cat ? .semibold : .regular))
                                .foregroundStyle(activeCategory == cat ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                            Rectangle()
                                .fill(activeCategory == cat ? DesignTokens.accentTeal : .clear)
                                .frame(height: 2)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var sortHeader: some View {
        HStack(spacing: Layout.columnSpacing) {
            Color.clear
                .frame(width: Layout.favoriteColumnWidth, height: 1)

            sortHeaderButton(store.t(.market), column: .market)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 3) {
                sortHeaderButton("Vol", column: .volume)
                Text("/")
                    .foregroundStyle(DesignTokens.textTertiary)
                sortHeaderButton("OI", column: .openInterest)
            }
            .frame(width: Layout.volumeColumnWidth, alignment: .center)

            HStack(spacing: 3) {
                sortHeaderButton("Last", column: .lastPrice)
                Text("/")
                    .foregroundStyle(DesignTokens.textTertiary)
                sortHeaderButton("24h", column: .change24h)
            }
            .frame(width: Layout.priceColumnWidth, alignment: .trailing)
        }
        .font(.system(size: 13))
        .foregroundStyle(DesignTokens.textSecondary)
        .padding(.horizontal, Layout.rowHorizontalPadding)
    }

    private func marketRow(_ market: MarketTicker) -> some View {
        Button {
            store.selectMarket(symbol: market.symbol)
            dismiss()
        } label: {
            HStack(spacing: Layout.columnSpacing) {
                Button {
                    store.toggleFavorite(symbol: market.symbol)
                } label: {
                    Image(systemName: market.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 16))
                        .foregroundStyle(market.isFavorite ? DesignTokens.accentAmber : DesignTokens.textTertiary)
                        .frame(width: Layout.favoriteColumnWidth, alignment: .center)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(market.baseAsset)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Text("\(market.maxLeverage)x")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DesignTokens.accentTeal)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(DesignTokens.accentTealMuted)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    Text(market.category)
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .center, spacing: 2) {
                    Text(TrimNumberFormatter.formatCompactUSD(market.volume24hUSDC, maxDecimals: 0))
                        .font(.system(size: 14))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                    Text(TrimNumberFormatter.formatCompactUSD(market.openInterestUSDC, maxDecimals: 0))
                        .font(.system(size: 12))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textSecondary)
                        .lineLimit(1)
                }
                .frame(width: Layout.volumeColumnWidth, alignment: .center)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(TrimNumberFormatter.formatPrice(market.markPrice, decimals: market.priceDecimals))
                        .font(.system(size: 16, weight: .semibold))
                        .tabularNumber()
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .priceFlash(market.markPrice, identity: market.symbol)
                    Text(TrimNumberFormatter.formatPercent(market.change24hPercent, maxDecimals: 2, signed: true))
                        .font(.system(size: 13, weight: .medium))
                        .tabularNumber()
                        .foregroundStyle(market.change24hPercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                        .lineLimit(1)
                }
                .frame(width: Layout.priceColumnWidth, alignment: .trailing)
            }
            .padding(.horizontal, Layout.rowHorizontalPadding)
            .padding(.vertical, 10)
            .background(market.symbol == store.activeTicker.symbol ? DesignTokens.surfaceElevated : .clear)
        }
    }
}
