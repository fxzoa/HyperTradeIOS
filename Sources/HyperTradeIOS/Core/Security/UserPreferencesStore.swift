import Foundation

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

    public init(
        favoriteSymbols: [String]? = nil,
        language: AppLanguage = .ja,
        isDarkMode: Bool = true,
        settings: SettingsState = SettingsState(),
        activeTimeframe: String = "1H",
        chartStyle: ChartStyleType = .candles,
        showMA: Bool = false,
        showBB: Bool = false,
        lastSelectedSymbol: String? = nil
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
