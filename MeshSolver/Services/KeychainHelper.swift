import Foundation
import Security

enum KeychainHelper {
    private static let service = "ru.mesh.solver.keys"

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func save(_ value: String, for account: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        delete(for: account)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8) else {
            return
        }

        var query = baseQuery(account: account)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] =
            kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load(for account: String) -> String {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return ""
        }
        return value
    }

    static func delete(for account: String) {
        SecItemDelete(baseQuery(account: account) as CFDictionary)
    }

    static func hasKey(for account: String) -> Bool {
        !load(for: account).isEmpty
    }

    static func keyAccount(for provider: AIProvider) -> String {
        "ai_key_\(provider.rawValue)"
    }
}