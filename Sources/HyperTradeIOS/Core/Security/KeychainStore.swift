import Foundation
#if canImport(Security)
import Security
#endif

public enum HyperliquidNetwork: String, Codable, CaseIterable, Identifiable, Sendable {
    case mainnet
    case testnet

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .mainnet: return "MAINNET"
        case .testnet: return "TESTNET"
        }
    }

    public var infoURL: URL {
        switch self {
        case .mainnet: return URL(string: "https://api.hyperliquid.xyz/info")!
        case .testnet: return URL(string: "https://api.hyperliquid-testnet.xyz/info")!
        }
    }

    public var exchangeURL: URL {
        switch self {
        case .mainnet: return URL(string: "https://api.hyperliquid.xyz/exchange")!
        case .testnet: return URL(string: "https://api.hyperliquid-testnet.xyz/exchange")!
        }
    }

    public var wsURL: URL {
        switch self {
        case .mainnet: return URL(string: "wss://api.hyperliquid.xyz/ws")!
        case .testnet: return URL(string: "wss://api.hyperliquid-testnet.xyz/ws")!
        }
    }

    public var agentSource: String {
        switch self {
        case .mainnet: return "a"
        case .testnet: return "b"
        }
    }
}

/// Non-secret wallet profile metadata aligned with hl-trade-rs `UserProfile`.
/// The API/Agent private key is NEVER stored inside this struct or UserDefaults;
/// it lives exclusively inside Keychain.
public struct WalletProfile: Codable, Sendable, Equatable {
    public var name: String
    public var walletAddress: String
    public var network: HyperliquidNetwork
    public var slippageBps: Int

    public init(
        name: String = "Main",
        walletAddress: String,
        network: HyperliquidNetwork = .mainnet,
        slippageBps: Int = 100
    ) {
        self.name = name
        self.walletAddress = walletAddress.lowercased()
        self.network = network
        self.slippageBps = slippageBps
    }

    public var shortAddress: String {
        guard walletAddress.count > 12 else { return walletAddress }
        return "\(walletAddress.prefix(6))...\(walletAddress.suffix(4))"
    }

    public static func validateEthAddress(_ address: String) throws -> String {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("0x") || trimmed.hasPrefix("0X"), trimmed.count == 42 else {
            throw WalletValidationError.invalidAddress
        }
        let hexPart = trimmed.dropFirst(2)
        guard hexPart.allSatisfy({ $0.isHexDigit }) else {
            throw WalletValidationError.invalidAddress
        }
        return "0x" + hexPart.lowercased()
    }

    public static func validatePrivateKeyHex(_ key: String) throws -> String {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = trimmed.hasPrefix("0x") || trimmed.hasPrefix("0X") ? String(trimmed.dropFirst(2)) : trimmed
        guard raw.count == 64, raw.allSatisfy({ $0.isHexDigit }) else {
            throw WalletValidationError.invalidPrivateKey
        }
        return "0x" + raw.lowercased()
    }
}

public enum WalletValidationError: LocalizedError, Sendable {
    case emptyName
    case invalidAddress
    case invalidPrivateKey
    case keychainFailure(status: Int32)

    public var errorDescription: String? {
        switch self {
        case .emptyName: return "Profile name cannot be empty."
        case .invalidAddress: return "Invalid Ethereum wallet address (expected 0x + 40 hex chars)."
        case .invalidPrivateKey: return "Invalid API/Agent private key (expected 64 hex chars)."
        case .keychainFailure(let status): return "Keychain operation failed (OSStatus: \(status))."
        }
    }
}

public protocol KeychainStoring: Sendable {
    func savePrivateKey(_ privateKey: String, account: String) throws
    func loadPrivateKey(account: String) throws -> String?
    func deletePrivateKey(account: String) throws
}

#if canImport(Security)
/// Production Keychain storage using `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
/// so the API/Agent trading key never leaves the device backup or plaintext disk.
public struct SystemKeychainStore: KeychainStoring {
    public let service: String

    public init(service: String = "com.hypertrade.ios.agent-key") {
        self.service = service
    }

    public func savePrivateKey(_ privateKey: String, account: String) throws {
        guard let data = privateKey.data(using: .utf8) else {
            throw WalletValidationError.invalidPrivateKey
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.lowercased()
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw WalletValidationError.keychainFailure(status: addStatus)
            }
        } else if status != errSecSuccess {
            throw WalletValidationError.keychainFailure(status: status)
        }
    }

    public func loadPrivateKey(account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.lowercased(),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw WalletValidationError.keychainFailure(status: status)
        }
        return String(data: data, encoding: .utf8)
    }

    public func deletePrivateKey(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.lowercased()
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw WalletValidationError.keychainFailure(status: status)
        }
    }
}
#endif

/// Thread-safe in-memory Keychain fallback for Linux tests and previews.
public final class InMemoryKeychainStore: KeychainStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]

    public init() {}

    public func savePrivateKey(_ privateKey: String, account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[account.lowercased()] = privateKey
    }

    public func loadPrivateKey(account: String) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[account.lowercased()]
    }

    public func deletePrivateKey(account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: account.lowercased())
    }
}

/// Manages persisting non-secret `WalletProfile` metadata alongside the
/// Keychain-backed API/Agent private key.
public final class WalletProfileStore: @unchecked Sendable {
    private static let metadataKey = "com.hypertrade.ios.wallet-profile"
    private let defaults: UserDefaults
    private let keychain: any KeychainStoring

    public init(
        defaults: UserDefaults = .standard,
        keychain: (any KeychainStoring)? = nil
    ) {
        self.defaults = defaults
        if let keychain {
            self.keychain = keychain
        } else {
            #if canImport(Security)
            self.keychain = SystemKeychainStore()
            #else
            self.keychain = InMemoryKeychainStore()
            #endif
        }
    }

    public func save(profile: WalletProfile, privateKey: String) throws -> WalletProfile {
        let name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            throw WalletValidationError.emptyName
        }
        let normalizedAddress = try WalletProfile.validateEthAddress(profile.walletAddress)
        let normalizedKey = try WalletProfile.validatePrivateKeyHex(privateKey)
        let cleanProfile = WalletProfile(
            name: name,
            walletAddress: normalizedAddress,
            network: profile.network,
            slippageBps: profile.slippageBps
        )

        try keychain.savePrivateKey(normalizedKey, account: normalizedAddress)
        let encoded = try JSONEncoder().encode(cleanProfile)
        defaults.set(encoded, forKey: Self.metadataKey)
        return cleanProfile
    }

    public func loadProfile() -> WalletProfile? {
        guard let data = defaults.data(forKey: Self.metadataKey) else { return nil }
        return try? JSONDecoder().decode(WalletProfile.self, from: data)
    }

    public func loadPrivateKey(for profile: WalletProfile) throws -> String? {
        try keychain.loadPrivateKey(account: profile.walletAddress)
    }

    public func hasPrivateKey(for profile: WalletProfile) -> Bool {
        (try? loadPrivateKey(for: profile)) != nil
    }

    public func deleteProfile() throws {
        if let current = loadProfile() {
            try keychain.deletePrivateKey(account: current.walletAddress)
        }
        defaults.removeObject(forKey: Self.metadataKey)
    }
}
