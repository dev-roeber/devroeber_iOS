import Foundation
#if canImport(Security)
import Security
#endif

public struct Credentials: Codable, Sendable, Equatable {
    public var username: String
    public var password: String

    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
}

/// Ablage der Zugangsdaten für die stille Neuanmeldung (Übergang bis zum Geräte-Token in v0.3).
public protocol CredentialStore: Sendable {
    func load() throws -> Credentials?
    func save(_ credentials: Credentials) throws
    func delete() throws
}

public final class InMemoryCredentialStore: CredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: Credentials?

    public init(_ value: Credentials? = nil) {
        self.value = value
    }

    public func load() throws -> Credentials? { lock.withLock { value } }
    public func save(_ credentials: Credentials) throws { lock.withLock { value = credentials } }
    public func delete() throws { lock.withLock { value = nil } }
}

#if canImport(Security)
/// Speichert die Zugangsdaten je Server im iOS-Schlüsselbund, nur auf diesem Gerät, nach erstem Entsperren.
public struct KeychainCredentialStore: CredentialStore {
    public struct KeychainError: Error, Sendable { public let status: OSStatus }

    /// Gemeinsame Schlüsselbund-Gruppe von App und Widget-Erweiterung (Entitlement `keychain-access-groups`).
    public static let sharedAccessGroup = "XAGR3K7XDJ.de.roeber.devroeber.shared"

    private let service: String
    private let account: String
    private let accessGroup: String?

    /// - Parameter accessGroup: Gruppe, in die gespeichert wird (App und Widget teilen sie). `nil` = Standardgruppe.
    public init(environment: ServerEnvironment, service: String = "de.devroeber.app.credentials",
                accessGroup: String? = nil) {
        self.service = service
        self.account = environment.host
        self.accessGroup = accessGroup
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private var groupQuery: [String: Any] {
        var query = baseQuery
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        return query
    }

    public func load() throws -> Credentials? {
        if let found = try read(groupQuery) { return found }
        // Ältere Einträge liegen in der Standardgruppe der App: einmalig in die gemeinsame Gruppe kopieren.
        guard accessGroup != nil, let legacy = try read(baseQuery) else { return nil }
        try? save(legacy)
        return legacy
    }

    private func read(_ base: [String: Any]) throws -> Credentials? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw KeychainError(status: status) }
        return try JSONDecoder().decode(Credentials.self, from: data)
    }

    public func save(_ credentials: Credentials) throws {
        let data = try JSONEncoder().encode(credentials)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(groupQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let addStatus = SecItemAdd(groupQuery.merging(attributes) { $1 } as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError(status: addStatus) }
        } else if status != errSecSuccess {
            throw KeychainError(status: status)
        }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }
}
#endif
