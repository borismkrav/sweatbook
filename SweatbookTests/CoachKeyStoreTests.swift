import Foundation
import Testing
@testable import Sweatbook

/// Runs against the simulator's real Keychain, each test under its own service name.
struct CoachKeyStoreTests {
    private let store = CoachKeyStore(service: "SweatbookTests.\(UUID().uuidString)")

    @Test func startsEmpty() async throws {
        #expect(try await store.apiKey(for: .bedrock) == nil)
    }

    @Test func savesTrimmedKeyAndReplacesIt() async throws {
        try await store.save("  first-key \n", for: .bedrock)
        #expect(try await store.apiKey(for: .bedrock) == "first-key")

        try await store.save("second-key", for: .bedrock)
        #expect(try await store.apiKey(for: .bedrock) == "second-key")

        try await store.deleteAPIKey(for: .bedrock)
    }

    @Test func eachProviderKeepsItsOwnKey() async throws {
        try await store.save("bedrock-key", for: .bedrock)
        try await store.save("anthropic-key", for: .anthropic)

        #expect(try await store.apiKey(for: .bedrock) == "bedrock-key")
        #expect(try await store.apiKey(for: .anthropic) == "anthropic-key")

        try await store.deleteAPIKey(for: .bedrock)
        try await store.deleteAPIKey(for: .anthropic)
    }

    @Test func savingEmptyKeyRemovesIt() async throws {
        try await store.save("key", for: .anthropic)
        try await store.save("   ", for: .anthropic)
        #expect(try await store.apiKey(for: .anthropic) == nil)
    }
}
