import SwiftUI

private enum MarketSortColumn: CaseIterable {
    case market
    case volume
    case openInterest
    case lastPrice
    case change24h
}

struct PairSelectorSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""
    @State private var selectedCategory: String = "All"
    @State private var sortColumn: MarketSortColumn = .volume
    @State private var sortAscending: Bool = false

    private let categories = ["All", "Favorites", "Perp", "Layer 1", "AI", "DeFi"]

    private var filteredMarkets: [MarketTicker] {
        let filtered = store.markets.filter { market in
            let matchesQuery = query.trimmingCharacters(in: .whitespaces).isEmpty
                || market.symbol.localizedCaseInsensitiveContains(query)
                || market.baseAsset.localizedCaseInsensitiveContains(query)
            let matchesCategory: Bool
            switch selectedCategory {
            case "Favorites": matchesCategory = market.isFavorite
            case "All": matchesCategory = true
            default: matchesCategory = market.category == selectedCategory
            }
            return matchesQuery && matchesCategory
        }
        return filtered.sorted { lhs, rhs in
            let ascending: Bool
            switch sortColumn {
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
            return sortAscending ? ascending : !ascending
        }
    }

    private func toggleSort(_ column: MarketSortColumn) {
        if sortColumn == column {
            sortAscending.toggle()
        } else {
            sortColumn = column
            sortAscending = (column == .market)
        }
    }

    private func sortHeaderButton(_ title: String, column: MarketSortColumn) -> some View {
        let isActive = (sortColumn == column)
        let iconName = isActive ? (sortAscending ? "chevron.up" : "chevron.down") : "chevron.up.chevron.down"
        return Button {
            toggleSort(column)
        } label: {
            HStack(spacing: 2) {
                Text(title)
                    .fontWeight(isActive ? .semibold : .regular)
                    .foregroundStyle(isActive ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                Image(systemName: iconName)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(isActive ? DesignTokens.accentTeal : DesignTokens.textTertiary)
            }
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                // Search bar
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

                // Category tabs
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(categories, id: \.self) { cat in
                            let label: String = {
                                if cat == "All" { return store.t(.allMarkets) }
                                if cat == "Favorites" { return store.t(.favorites) }
                                return cat
                            }()
                            Button {
                                selectedCategory = cat
                            } label: {
                                VStack(spacing: 4) {
                                    Text(label)
                                        .font(.system(size: 13, weight: selectedCategory == cat ? .semibold : .regular))
                                        .foregroundStyle(selectedCategory == cat ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                                    Rectangle()
                                        .fill(selectedCategory == cat ? DesignTokens.accentTeal : .clear)
                                        .frame(height: 2)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                }

                // Column header
                HStack(spacing: 6) {
                    sortHeaderButton(store.t(.market), column: .market)
                    Spacer()
                    HStack(spacing: 3) {
                        sortHeaderButton("Vol", column: .volume)
                        Text("/")
                            .foregroundStyle(DesignTokens.textTertiary)
                        sortHeaderButton("OI", column: .openInterest)
                    }
                    HStack(spacing: 3) {
                        sortHeaderButton("Last", column: .lastPrice)
                        Text("/")
                            .foregroundStyle(DesignTokens.textTertiary)
                        sortHeaderButton("24h", column: .change24h)
                    }
                    .frame(width: 96, alignment: .trailing)
                }
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textSecondary)
                .padding(.horizontal, 14)

                Divider().background(DesignTokens.border)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredMarkets) { market in
                            Button {
                                store.selectMarket(symbol: market.symbol)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    Button {
                                        store.toggleFavorite(symbol: market.symbol)
                                    } label: {
                                        Image(systemName: market.isFavorite ? "star.fill" : "star")
                                            .font(.system(size: 13))
                                            .foregroundStyle(market.isFavorite ? DesignTokens.accentAmber : DesignTokens.textTertiary)
                                    }
                                    .buttonStyle(.plain)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(market.symbol)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(DesignTokens.textPrimary)
                                            Text("\(market.maxLeverage)x")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(DesignTokens.accentTeal)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(DesignTokens.accentTealMuted)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                        Text(market.category)
                                            .font(.system(size: 10))
                                            .foregroundStyle(DesignTokens.textSecondary)
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(TrimNumberFormatter.formatCompactUSD(market.volume24hUSDC))
                                            .font(.system(size: 11))
                                            .tabularNumber()
                                            .foregroundStyle(DesignTokens.textPrimary)
                                        Text(TrimNumberFormatter.formatCompactUSD(market.openInterestUSDC))
                                            .font(.system(size: 10))
                                            .tabularNumber()
                                            .foregroundStyle(DesignTokens.textSecondary)
                                    }

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(TrimNumberFormatter.formatPrice(market.markPrice, decimals: market.priceDecimals))
                                            .font(.system(size: 13, weight: .semibold))
                                            .tabularNumber()
                                            .foregroundStyle(DesignTokens.textPrimary)
                                        Text(TrimNumberFormatter.formatPercent(market.change24hPercent, maxDecimals: 2, signed: true))
                                            .font(.system(size: 10, weight: .medium))
                                            .tabularNumber()
                                            .foregroundStyle(market.change24hPercent >= 0 ? DesignTokens.accentTeal : DesignTokens.accentCoral)
                                    }
                                    .frame(width: 78, alignment: .trailing)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(market.symbol == store.activeTicker.symbol ? DesignTokens.surfaceElevated : .clear)
                            }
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
}
