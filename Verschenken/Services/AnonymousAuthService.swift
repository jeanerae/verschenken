import Foundation
import Security

/// Zero-login, 100% anonymous identity persisted securely in iOS Keychain.
/// No name, no email, no phone number, no profile photo.
final class AnonymousAuthService {
    static let shared = AnonymousAuthService()

    private let service = "com.verschenken.app.identity"
    private let account = "anonymousUserID"

    private(set) lazy var currentUserID: String = {
        if let existing = readFromKeychain() {
            return existing
        }
        let fresh = "anon-\(UUID().uuidString.lowercased())"
        saveToKeychain(fresh)
        return fresh
    }()

    private init() {}

    private func readFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let id = String(data: data, encoding: .utf8),
              !id.isEmpty else {
            return nil
        }
        return id
    }

    private func saveToKeychain(_ value: String) {
        guard let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        var insertQuery = query
        insertQuery[kSecValueData as String] = data
        insertQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(insertQuery as CFDictionary, nil)
    }
}
