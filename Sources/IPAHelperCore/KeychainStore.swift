import Foundation
import Security

public final class KeychainStore: @unchecked Sendable {
    private let service = Bundle.main.bundleIdentifier ?? "com.ixlab.IPAHelper"

    public init() {}

    public func save<T: Codable>(_ value: T, forKey key: String) throws {
        let data = try encode(value)
        try set(data, key: key)
    }

    public func load<T: Codable>(_ type: T.Type, forKey key: String) throws -> T? {
        guard let data = try get(key: key) else {
            return nil
        }
        let value = try JSONDecoder().decode(type, from: data)
        // Re-encoding drops legacy keys that are intentionally absent from the type's CodingKeys.
        if let sanitizedData = try? encode(value), sanitizedData != data {
            // Migration is best-effort: keep the decoded value and retry next launch if writing fails.
            try? set(sanitizedData, key: key)
        }
        return value
    }

    public func remove(forKey key: String) throws {
        try delete(key: key)
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(value)
    }

    private func set(_ data: Data, key: String) throws {
        let query = baseQuery(key: key)
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)

        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw AppStoreClientError.requestFailed("Failed to update Keychain item: \(updateStatus)")
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw AppStoreClientError.requestFailed("Failed to add Keychain item: \(addStatus)")
        }
    }

    private func get(key: String) throws -> Data? {
        var query = baseQuery(key: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess, let data = item as? Data else {
            throw AppStoreClientError.requestFailed("Failed to read Keychain item: \(status)")
        }

        return data
    }

    private func delete(key: String) throws {
        let status = SecItemDelete(baseQuery(key: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AppStoreClientError.requestFailed("Failed to delete Keychain item: \(status)")
        }
    }

    private func baseQuery(key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }
}
