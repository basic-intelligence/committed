import Foundation
import Security

/// Stores the GitHub access token. The token never leaves storage except to be
/// attached to a request `Authorization` header.
protocol GitHubCredentialStoring: Sendable {
    func read() -> String?
    func save(_ token: String)
    func clear()
}

/// Keychain-backed store (generic password keyed by service + account). Works under
/// the app sandbox with no extra entitlement for the app's own keychain item.
final class KeychainGitHubCredentialStore: GitHubCredentialStoring, @unchecked Sendable {
    let service: String
    private let account: String
    private let accessibility: CFString
    let accessGroup: String?

    /// The Mac keeps the token readable only while unlocked. The iPhone needs it after first
    /// unlock: background refresh and a background launch run while the phone is locked, and a
    /// token that reads as nil there would look like a Disconnect.
    static var defaultAccessibility: CFString {
        #if os(iOS)
        kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #else
        kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        #endif
    }

    /// On iPhone, store the token in the App Group Keychain access group (no Team ID prefix) so
    /// it remains readable after an App Store Connect transfer to a new team. On Mac, keep the
    /// default file keychain group (`nil`).
    static var defaultAccessGroup: String? {
        #if os(iOS)
        AvatarCache.appGroup
        #else
        nil
        #endif
    }

    init(
        service: String = "com.addisonk.CommitStandings.github",
        account: String = "oauth-token",
        accessibility: CFString = KeychainGitHubCredentialStore.defaultAccessibility,
        accessGroup: String? = KeychainGitHubCredentialStore.defaultAccessGroup
    ) {
        self.service = service
        self.account = account
        self.accessibility = accessibility
        self.accessGroup = accessGroup
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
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
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        // Never block app launch on an interactive keychain prompt: if the item can't be read
        // without UI (e.g. an ACL/signature mismatch, as happens with ad-hoc dev/test builds),
        // fail gracefully to nil (signed-out) rather than hanging the main thread on a dialog.
        // The Developer ID-signed release reads its own item without any UI, so this is a no-op
        // there.
        query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUISkip
        query[kSecReturnAttributes as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let attributes = item as? [String: Any] else {
            return nil
        }
        return attributes
    }

    @discardableResult
    private func write(_ token: String, toAccessGroup targetGroup: String?) -> OSStatus {
        let targetQuery = query(accessGroup: targetGroup)
        // Delete-then-add keeps the item unique (an update would otherwise duplicate).
        SecItemDelete(targetQuery as CFDictionary)
        var attributes = targetQuery
        attributes[kSecValueData as String] = Data(token.utf8)
        // Explicit least-privilege accessibility (see `defaultAccessibility`), never migrated to
        // another device via encrypted backups.
        attributes[kSecAttrAccessible as String] = accessibility
        return SecItemAdd(attributes as CFDictionary, nil)
    }

    private func deleteItemsOutside(accessGroup targetGroup: String) {
        var lookup = baseQuery
        lookup[kSecReturnAttributes as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitAll
        lookup[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUISkip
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

    func read() -> String? {
        if let targetGroup = accessGroup,
           let attributes = copyMatching(accessGroup: targetGroup),
           let data = attributes[kSecValueData as String] as? Data,
           let token = String(data: data, encoding: .utf8) {
            if Self.needsMigration(stored: attributes[kSecAttrAccessible as String] as? String, to: accessibility) {
                SecItemUpdate(query(accessGroup: targetGroup) as CFDictionary, [kSecAttrAccessible as String: accessibility] as CFDictionary)
            }
            return token
        }

        guard let attributes = copyMatching(accessGroup: nil),
              let data = attributes[kSecValueData as String] as? Data,
              let token = String(data: data, encoding: .utf8) else {
            return nil
        }

        // Move a legacy Team-ID-prefixed item into the App Group access group on first read.
        // kSecAttrAccessGroup is immutable via SecItemUpdate, so add to the new group first and
        // only delete the legacy group's item if SecItemAdd succeeds.
        if let targetGroup = accessGroup {
            let legacyGroup = attributes[kSecAttrAccessGroup as String] as? String
            if legacyGroup != targetGroup, write(token, toAccessGroup: targetGroup) == errSecSuccess {
                if let legacyGroup, !legacyGroup.isEmpty {
                    SecItemDelete(query(accessGroup: legacyGroup) as CFDictionary)
                }
                return token
            }
        }

        // iPhone builds before the Committed relay (#45) saved it as "when unlocked": move it over.
        if Self.needsMigration(stored: attributes[kSecAttrAccessible as String] as? String, to: accessibility) {
            SecItemUpdate(baseQuery as CFDictionary, [kSecAttrAccessible as String: accessibility] as CFDictionary)
        }
        return token
    }

    /// Whether a token saved with `stored` accessibility should move to `wanted`. Only the old
    /// "when unlocked" token moves, and only to something else: the iPhone's pre-relay builds saved
    /// it that way. The Mac wants "when unlocked" itself, so a Mac read never writes, whatever its
    /// file keychain reports.
    static func needsMigration(stored: String?, to wanted: CFString) -> Bool {
        let whenUnlocked = kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String
        return stored == whenUnlocked && wanted as String != whenUnlocked
    }

    func save(_ token: String) {
        if let targetGroup = accessGroup {
            let status = write(token, toAccessGroup: targetGroup)
            if status == errSecSuccess {
                deleteItemsOutside(accessGroup: targetGroup)
                return
            }
            if status != errSecMissingEntitlement {
                return
            }
        }
        write(token, toAccessGroup: nil)
    }

    func clear() {
        SecItemDelete(baseQuery as CFDictionary)
        if let targetGroup = accessGroup {
            SecItemDelete(query(accessGroup: targetGroup) as CFDictionary)
        }
    }
}

/// In-memory double for tests (no real Keychain dependency in CI).
final class InMemoryGitHubCredentialStore: GitHubCredentialStoring, @unchecked Sendable {
    private var token: String?
    init(token: String? = nil) { self.token = token }
    func read() -> String? { token }
    func save(_ token: String) { self.token = token }
    func clear() { token = nil }
}
