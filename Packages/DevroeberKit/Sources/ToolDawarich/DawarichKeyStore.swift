import Foundation
#if canImport(Security)
import Security
#endif

/// Hält den persönlichen Dawarich-API-Key im Schlüsselbund (nur dieses Gerät, nach erstem Entsperren).
/// Den Key zeigt Dawarich im eigenen Konto an; die App liest ihn nie vom Server.
public protocol DawarichKeyStore: Sendable {
    func load() -> String?
    func save(_ key: String) throws
    func delete()
}

public final class InMemoryDawarichKeyStore: DawarichKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: String?
    public init(_ value: String? = nil) { self.value = value }
    public func load() -> String? { lock.withLock { value } }
    public func save(_ key: String) throws { lock.withLock { value = key } }
    public func delete() { lock.withLock { value = nil } }
}

#if canImport(Security)
public struct KeychainDawarichKeyStore: DawarichKeyStore {
    public struct KeychainError: Error, Sendable { public let status: OSStatus }
    let account: String

    public init(host: String) { self.account = host }

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "de.devroeber.app.dawarich",
            kSecAttrAccount as String: account,
        ]
    }

    public func load() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ key: String) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let added = SecItemAdd(query.merging(attributes) { $1 } as CFDictionary, nil)
            guard added == errSecSuccess else { throw KeychainError(status: added) }
        } else if status != errSecSuccess {
            throw KeychainError(status: status)
        }
    }

    public func delete() { SecItemDelete(query as CFDictionary) }
}
#endif
