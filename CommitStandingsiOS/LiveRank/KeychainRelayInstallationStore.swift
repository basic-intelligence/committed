import Foundation
import Security

/// The relay installation (ID, secret, registered flag) as one Keychain item, readable after
/// first unlock so a background launch can report a relay-started activity while the phone is
/// locked. Stored in the App Group Keychain access group (no Team ID prefix) so it survives an
/// App Store Connect transfer between teams. Never backed up to another device: a restored phone
/// registers as a new installation.
final class KeychainRelayInstallationStore: RelayInstallationStoring {
    private let service: String
    private let account = "installation"
    let accessGroup: String?

    init(
        service: String = "com.addisonk.CommitStandings.iOS.relay",
        accessGroup: String? = AvatarCache.appGroup
    ) {
        self.service = service
        self.accessGroup = accessGroup
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func query(accessGroup: String?) -> [String: Any] {
        var query = baseQuery
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private func copyMatching(accessGroup: String?) -> [String: Any]? {
        var query = self.query(accessGroup: accessGroup)
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let attributes = item as? [String: Any] else {
            return nil
        }
        return attributes
    }

    @discardableResult
    private func write(_ data: Data, toAccessGroup targetGroup: String?) -> OSStatus {
        let targetQuery = query(accessGroup: targetGroup)
        SecItemDelete(targetQuery as CFDictionary)
        var attributes = targetQuery
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil)
    }

    private func deleteItemsOutside(accessGroup targetGroup: String) {
        var lookup = baseQuery
        lookup[kSecReturnAttributes as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitAll
        var result: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else {
            return
        }
        for item in items {
            if let group = item[kSecAttrAccessGroup as String] as? String, group != targetGroup {
                SecItemDelete(query(accessGroup: group) as CFDictionary)
            }
        }
    }

    func load() -> RelayInstallation? {
        if let targetGroup = accessGroup,
           let attributes = copyMatching(accessGroup: targetGroup),
           let data = attributes[kSecValueData as String] as? Data,
           let installation = try? JSONDecoder().decode(RelayInstallation.self, from: data) {
            return installation
        }

        guard let attributes = copyMatching(accessGroup: nil),
              let data = attributes[kSecValueData as String] as? Data,
              let installation = try? JSONDecoder().decode(RelayInstallation.self, from: data) else {
            return nil
        }

        if let targetGroup = accessGroup {
            let legacyGroup = attributes[kSecAttrAccessGroup as String] as? String
            if legacyGroup != targetGroup, write(data, toAccessGroup: targetGroup) == errSecSuccess {
                if let legacyGroup, !legacyGroup.isEmpty {
                    SecItemDelete(query(accessGroup: legacyGroup) as CFDictionary)
                }
            }
        }
        return installation
    }

    func save(_ installation: RelayInstallation) {
        guard let data = try? JSONEncoder().encode(installation) else { return }
        if let targetGroup = accessGroup {
            let status = write(data, toAccessGroup: targetGroup)
            if status == errSecSuccess {
                deleteItemsOutside(accessGroup: targetGroup)
                return
            }
            if status != errSecMissingEntitlement {
                return
            }
        }
        write(data, toAccessGroup: nil)
    }
}
