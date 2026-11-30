// Keeps the backend session token in the Keychain, readable only on this device after first unlock.
import Foundation
import Security

struct KeychainStore: Sendable {
    enum KeychainError: Error, Equatable {
        case unexpectedStatus(OSStatus)
    }

    let service: String
    let account: String

    init(service: String = "edu.guc.netw903.confluo.session", account: String = "session-token") {
        self.service = service
        self.account = account
    }

    /// Identifies our one Keychain item.
    private var itemQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    /// Replaces any stored token with `token`.
    func save(_ token: String) throws {
        delete()
        var attributes = itemQuery
        attributes[kSecValueData as String] = Data(token.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    /// The stored token, or nil if there is none.
    func load() -> String? {
        var query = itemQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Removes the token. Deleting a missing item is not an error.
    func delete() {
        SecItemDelete(itemQuery as CFDictionary)
    }
}
