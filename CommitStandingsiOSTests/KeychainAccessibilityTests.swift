import Foundation
import Security
import Testing
@testable import CommitStandingsiOS

/// On iPhone, background refresh and relay reporting run while the phone is locked, so the GitHub
/// token and the relay's install secret must be readable after first unlock. Uses its own
/// Keychain service names, never the app's real items.
@Suite(.serialized)
struct KeychainAccessibilityTests {
    private let service = "com.addisonk.CommitStandings.tests.\(UUID().uuidString)"

    private func itemAttributes(service: String, account: String, accessGroup: String? = nil) -> [String: Any]? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let attributes = item as? [String: Any] else { return nil }
        return attributes
    }

    private func allItems(service: String, account: String) -> [[String: Any]] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return [] }
        return items
    }

    private func accessibility(service: String, account: String, accessGroup: String? = nil) -> String? {
        itemAttributes(service: service, account: account, accessGroup: accessGroup)?[kSecAttrAccessible as String] as? String
    }

    private func delete(service: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccessGroup as String: AvatarCache.appGroup,
        ] as CFDictionary)
    }

    @Test func iPhoneSavesTheTokenForAfterFirstUnlockInTheAppGroup() {
        defer { delete(service: service) }
        let store = KeychainGitHubCredentialStore(service: service)

        store.save("gho_new")

        #expect(store.read() == "gho_new")
        let attributes = itemAttributes(service: service, account: "oauth-token", accessGroup: AvatarCache.appGroup)
        #expect(attributes?[kSecAttrAccessible as String] as? String
            == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect(attributes?[kSecAttrAccessGroup as String] as? String == AvatarCache.appGroup)
        #expect(allItems(service: service, account: "oauth-token").count == 1)

        store.clear()
        #expect(store.read() == nil)
        #expect(allItems(service: service, account: "oauth-token").isEmpty)
    }

    @Test func aTokenSavedByAnEarlierBuildMovesToAppGroupAndAfterFirstUnlockOnRead() {
        defer { delete(service: service) }
        // What builds before #45 saved: default team-prefixed group, readable only while unlocked.
        SecItemAdd([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "oauth-token",
            kSecValueData as String: Data("gho_old".utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ] as CFDictionary, nil)

        let token = KeychainGitHubCredentialStore(service: service).read()

        #expect(token == "gho_old")
        let items = allItems(service: service, account: "oauth-token")
        #expect(items.count == 1)
        #expect(items.first?[kSecAttrAccessGroup as String] as? String == AvatarCache.appGroup)
        #expect(items.first?[kSecAttrAccessible as String] as? String
            == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    @Test func relayInstallationRoundTripsAfterFirstUnlockInTheAppGroup() {
        defer { delete(service: service) }
        let store = KeychainRelayInstallationStore(service: service)
        #expect(store.load() == nil)

        let installation = RelayInstallation(id: "install-1234", secret: String(repeating: "a", count: 64), isRegistered: true)
        store.save(installation)
        store.save(installation)

        #expect(store.load() == installation)
        let attributes = itemAttributes(service: service, account: "installation", accessGroup: AvatarCache.appGroup)
        #expect(attributes?[kSecAttrAccessible as String] as? String
            == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect(attributes?[kSecAttrAccessGroup as String] as? String == AvatarCache.appGroup)
        #expect(allItems(service: service, account: "installation").count == 1)
    }

    @Test func aLegacyRelayInstallationMovesToAppGroupOnLoad() throws {
        defer { delete(service: service) }
        let installation = RelayInstallation(id: "install-legacy", secret: String(repeating: "b", count: 64), isRegistered: true)
        let data = try JSONEncoder().encode(installation)
        SecItemAdd([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "installation",
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ] as CFDictionary, nil)

        let loaded = KeychainRelayInstallationStore(service: service).load()

        #expect(loaded == installation)
        let items = allItems(service: service, account: "installation")
        #expect(items.count == 1)
        #expect(items.first?[kSecAttrAccessGroup as String] as? String == AvatarCache.appGroup)
        #expect(items.first?[kSecAttrAccessible as String] as? String
            == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }
}
