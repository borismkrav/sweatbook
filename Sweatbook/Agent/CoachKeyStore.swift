import Foundation
import Security

/// Keeps Coach API keys in the Keychain, one per provider, so switching provider doesn't erase
/// the other key.
///
/// The Keychain is iOS's store for secrets: encrypted with the device passcode, kept across app
/// updates, and unreadable by other apps. UserDefaults, SwiftData and plain files are not; they
/// show up in unencrypted backups. Items are `ThisDeviceOnly`, so they never sync through
/// iCloud Keychain or restore onto another phone, and `AfterFirstUnlock`, so Coach can still
/// answer while the phone locks mid-workout.
nonisolated struct CoachKeyStore: Sendable {
    nonisolated enum Failure: Error, Hashable, Sendable {
        case keychain(OSStatus)
        case unreadableItem
    }

    private let service: String

    init(service: String = "Sweatbook.Claude") {
        self.service = service
    }

    // MARK: Access

    // Keychain calls wait on a system service, so they run off the main actor.

    @concurrent func apiKey(for provider: CoachProvider) async throws(Failure) -> String? {
        var query = baseQuery(for: provider)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, let key = String(data: data, encoding: .utf8) else {
                throw .unreadableItem
            }
            return key
        case errSecItemNotFound:
            return nil
        default:
            throw .keychain(status)
        }
    }

    /// Saves or replaces the key. Saving an empty key removes it, matching a cleared field.
    @concurrent func save(_ apiKey: String, for provider: CoachProvider) async throws(Failure) {
        let apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = baseQuery(for: provider)
        guard !apiKey.isEmpty else {
            try Self.delete(query)
            return
        }

        let attributes: [CFString: Any] = [
            kSecValueData: Data(apiKey.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw .keychain(status) }
    }

    @concurrent func deleteAPIKey(for provider: CoachProvider) async throws(Failure) {
        try Self.delete(baseQuery(for: provider))
    }

    // MARK: Helpers

    private func baseQuery(for provider: CoachProvider) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: "\(provider.rawValue)-api-key",
        ]
    }

    private static func delete(_ query: [CFString: Any]) throws(Failure) {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw .keychain(status) }
    }
}

// MARK: - LocalizedError

nonisolated extension CoachKeyStore.Failure: LocalizedError {
    var errorDescription: String? {
        String(localized: "Couldn’t access the saved API key.")
    }

    var recoverySuggestion: String? {
        String(localized: "Unlock your iPhone and try again. If it keeps happening, enter the key again in Settings.")
    }
}
