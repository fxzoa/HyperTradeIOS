import SwiftUI

struct PairSelectorSheet: View {
    @Bindable var store: TradingStore
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""
    @State private var selectedCategory: String = "All"

    private let categories = ["All", "Favorites", "Layer 1", "AI", "DeFi"]

    private var filteredMarkets: [MarketTicker] {
        store.markets.filter { market in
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
                HStack {
                    Text(store.t(.market))
                    Spacer()
                    Text(store.t(.volOI))
                    Spacer()
                    Text(store.t(.lastPrice24h))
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
                                        Text(formatCompactUSD(market.volume24hUSDC))
                                            .font(.system(size: 11))
                                            .tabularNumber()
                                            .foregroundStyle(DesignTokens.textPrimary)
                                        Text(formatCompactUSD(market.openInterestUSDC))
                                            .font(.system(size: 10))
                                            .tabularNumber()
                                            .foregroundStyle(DesignTokens.textSecondary)
                                    }

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(String(format: "%.\(market.priceDecimals)f", market.markPrice))
                                            .font(.system(size: 13, weight: .semibold))
                                            .tabularNumber()
                                            .foregroundStyle(DesignTokens.textPrimary)
                                        let sign = market.change24hPercent >= 0 ? "+" : ""
                                        Text("\(sign)\(String(format: "%.2f", market.change24hPercent))%")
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

    private func formatCompactUSD(_ value: Double) -> String {
        if value >= 1_000_000_000 { return String(format: "$%.2fB", value / 1_000_000_000) }
        if value >= 1_000_000 { return String(format: "$%.1fM", value / 1_000_000) }
        return String(format: "$%.0f", value)
    }
}
