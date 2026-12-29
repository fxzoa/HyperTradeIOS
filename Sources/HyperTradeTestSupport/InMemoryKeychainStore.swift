import Foundation
import HyperTradeCore

/// Thread-safe in-memory Keychain fallback for unit tests and non-Apple platforms.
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
