import Foundation
import Security

/// Thread-safe Keychain wrapper using kSecAttrAccessibleWhenUnlockedThisDeviceOnly.
final class KeychainService: @unchecked Sendable {

    static let shared = KeychainService()
    private let accessGroup: String? = nil  // nil = default app group

    private init() {}

    // MARK: - Save

    func save(tag: String, data: Data) throws {
        let query: [String: Any] = buildQuery(tag: tag)

        // Try update first
        let updateAttributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)

        if updateStatus == errSecItemNotFound {
            // Item doesn't exist: add it
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.saveFailed(status: addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw KeychainError.saveFailed(status: updateStatus)
        }
    }

    func saveString(tag: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.invalidData
        }
        try save(tag: tag, data: data)
    }

    // MARK: - Load

    func load(tag: String) throws -> Data? {
        var query = buildQuery(tag: tag)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw KeychainError.loadFailed(status: status)
        }
        return result as? Data
    }

    func loadString(tag: String) throws -> String? {
        guard let data = try load(tag: tag) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Delete

    func delete(tag: String) throws {
        let query = buildQuery(tag: tag)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.deleteFailed(status: status)
        }
    }

    func deleteAll() throws {
        let secClasses: [CFString] = [
            kSecClassGenericPassword,
            kSecClassInternetPassword
        ]
        for secClass in secClasses {
            let query: [String: Any] = [kSecClass as String: secClass]
            SecItemDelete(query as CFDictionary)  // Ignore errors
        }
    }

    // MARK: - Private

    private func buildQuery(tag: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.countin.app",
            kSecAttrAccount as String: tag
        ]
        if let group = accessGroup {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }

    // MARK: - Errors

    enum KeychainError: LocalizedError {
        case saveFailed(status: OSStatus)
        case loadFailed(status: OSStatus)
        case deleteFailed(status: OSStatus)
        case invalidData

        var errorDescription: String? {
            switch self {
            case .saveFailed(let s):   return "Keychain save failed (OSStatus: \(s))"
            case .loadFailed(let s):   return "Keychain load failed (OSStatus: \(s))"
            case .deleteFailed(let s): return "Keychain delete failed (OSStatus: \(s))"
            case .invalidData:         return "Invalid data encoding"
            }
        }
    }
}

// MARK: - Well-known tags

extension KeychainService {
    enum Tags {
        static let encryptionKey   = "com.countin.app.encryptionKey"
        static let gmailAccessToken  = "com.countin.gmail.accessToken"
        static let gmailRefreshToken = "com.countin.gmail.refreshToken"
        static let gmailTokenExpiry  = "com.countin.gmail.tokenExpiry"
        static let gmailUserEmail    = "com.countin.gmail.userEmail"
    }
}
