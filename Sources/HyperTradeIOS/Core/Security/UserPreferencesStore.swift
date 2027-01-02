import Foundation

public enum MarketSortColumn: String, Codable, Sendable, CaseIterable {
    case market
    case volume
    case openInterest
    case lastPrice
    case change24h
}

public struct UserPreferences: Codable, Sendable, Equatable {
    public var favoriteSymbols: [String]?
    public var language: AppLanguage
    public var isDarkMode: Bool
    public var settings: SettingsState
    public var activeTimeframe: String
    public var chartStyle: ChartStyleType
    public var showMA: Bool
    public var showBB: Bool
    public var lastSelectedSymbol: String?
    public var marketSortColumn: MarketSortColumn?
    public var marketSortAscending: Bool?
    public var marketSelectedCategory: String?
    public var chartVisibleCandles: Int?

    public init(
        favoriteSymbols: [String]? = nil,
        language: AppLanguage = .ja,
        isDarkMode: Bool = true,
        settings: SettingsState = SettingsState(),
        activeTimeframe: String = "1H",
        chartStyle: ChartStyleType = .candles,
        showMA: Bool = false,
        showBB: Bool = false,
        lastSelectedSymbol: String? = nil,
        marketSortColumn: MarketSortColumn? = nil,
        marketSortAscending: Bool? = nil,
        marketSelectedCategory: String? = nil,
        chartVisibleCandles: Int? = nil
    ) {
        self.favoriteSymbols = favoriteSymbols
        self.language = language
        self.isDarkMode = isDarkMode
        self.settings = settings
        self.activeTimeframe = activeTimeframe
        self.chartStyle = chartStyle
        self.showMA = showMA
        self.showBB = showBB
        self.lastSelectedSymbol = lastSelectedSymbol
        self.marketSortColumn = marketSortColumn
        self.marketSortAscending = marketSortAscending
        self.marketSelectedCategory = marketSelectedCategory
        self.chartVisibleCandles = chartVisibleCandles
    }
}

/// Persists non-sensitive user preferences (favorites, display & trading settings) in UserDefaults.
public final class UserPreferencesStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    public init(
        defaults: UserDefaults = .standard,
        key: String = "com.hypertrade.userPreferences"
    ) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> UserPreferences {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(UserPreferences.self, from: data) else {
            return UserPreferences()
        }
        return decoded
    }

    public func save(_ preferences: UserPreferences) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: key)
    }

    public func clear() {
        defaults.removeObject(forKey: key)
    }
}
