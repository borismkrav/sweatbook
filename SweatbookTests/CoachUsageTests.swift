import Foundation
import SwiftData
import Testing
@testable import Sweatbook

// MARK: - Pricing

@MainActor
struct CoachPricingTests {
    private func dollars(_ model: String, _ usage: ClaudeUsage) -> Double {
        CoachPricing.dollars(for: CoachUsageRecord(model: model, usage: usage))
    }

    @Test func sonnetAndOpus55ReadCacheAtOneTwentiethOfInput() {
        #expect(abs(dollars("global.anthropic.claude-sonnet-5-5", ClaudeUsage(cacheReadInputTokens: 1_000_000)) - 0.10) < 1e-9)
        #expect(abs(dollars("claude-opus-5-5", ClaudeUsage(cacheReadInputTokens: 1_000_000)) - 0.20) < 1e-9)
    }

    @Test func fallbackModelsReadCacheAtOneTenthOfInput() {
        #expect(abs(dollars("global.anthropic.claude-opus-4-8", ClaudeUsage(cacheReadInputTokens: 1_000_000)) - 0.50) < 1e-9)
        #expect(abs(dollars("claude-sonnet-5", ClaudeUsage(cacheReadInputTokens: 1_000_000)) - 0.20) < 1e-9)
    }

    @Test func cacheWritesCostFiveMinuteRate() {
        #expect(abs(dollars("claude-sonnet-5-5", ClaudeUsage(cacheCreationInputTokens: 1_000_000)) - 2.50) < 1e-9)
    }

    @Test func outputUsesTheModelsOutputRate() {
        #expect(abs(dollars("claude-sonnet-5-5", ClaudeUsage(inputTokens: 1_000_000, outputTokens: 1_000_000)) - 12) < 1e-9)
        #expect(abs(dollars("claude-opus-5-5", ClaudeUsage(outputTokens: 1_000_000)) - 20) < 1e-9)
    }

    @Test func haikuUsesItsLongPromptRatesAbove100KPromptTokens() {
        #expect(CoachPricing.rates(for: "claude-haiku-5-5", promptTokens: 100_000)
            == .init(input: 0.10, output: 0.50, cacheRead: 0.01, cacheWrite: 0.125))
        #expect(CoachPricing.rates(for: "global.anthropic.claude-haiku-5-5", promptTokens: 100_001)
            == .init(input: 0.50, output: 2.50, cacheRead: 0.05, cacheWrite: 0.625))
    }

    @Test func recordStoresTheRatesItWasBilledAt() {
        let record = CoachUsageRecord(model: "claude-sonnet-5-5", usage: ClaudeUsage(inputTokens: 10))

        #expect(record.inputPrice == 2)
        #expect(record.outputPrice == 10)
        #expect(record.cacheReadPrice == 0.10)
        #expect(record.cacheWritePrice == 2.50)
    }

    /// A record keeps the cost it had when it happened, even after the rate card changes.
    @Test func costComesFromTheRecordsStoredRatesNotTheCurrentCard() {
        let old = CoachPricing.Rates(input: 3, output: 15, cacheRead: 0.30, cacheWrite: 3.75)
        let record = CoachUsageRecord(
            model: "claude-sonnet-5-5",
            usage: ClaudeUsage(inputTokens: 1_000_000, outputTokens: 1_000_000, cacheReadInputTokens: 1_000_000, cacheCreationInputTokens: 1_000_000),
            rates: old
        )

        #expect(abs(CoachPricing.dollars(for: record) - (3 + 15 + 0.30 + 3.75)) < 1e-9)
    }
}

// MARK: - Archive

@MainActor
struct CoachArchiveTests {
    @Test func archivedConversationLeavesHistoryButItsUsageStillCounts() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        let kept = CoachConversation(title: "Kept", kind: .question, systemPrompt: "")
        let archived = CoachConversation(title: "Archived", kind: .question, systemPrompt: "")
        context.insert(kept)
        context.insert(archived)
        let service = CoachService()
        service.recordUsage(ClaudeUsage(inputTokens: 10, outputTokens: 5), model: "claude-sonnet-5-5", in: context)

        service.archive(archived, in: context)

        let history = try context.fetch(FetchDescriptor<CoachConversation>(predicate: #Predicate { $0.archivedAt == nil }))
        #expect(history.map(\.title) == ["Kept"])
        #expect(archived.archivedAt != nil)
        #expect(try context.fetchCount(FetchDescriptor<CoachConversation>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<CoachUsageRecord>()) == 1)
    }

    @Test func unarchiveBringsAConversationBackToHistory() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        let conversation = CoachConversation(title: "Back", kind: .question, systemPrompt: "")
        context.insert(conversation)
        let service = CoachService()

        service.archive(conversation, in: context)
        service.unarchive(conversation, in: context)

        #expect(conversation.archivedAt == nil)
        #expect(try context.fetchCount(FetchDescriptor<CoachConversation>(predicate: #Predicate { $0.archivedAt == nil })) == 1)
    }

    @Test func deletingAConversationKeepsItsUsage() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        let empty = CoachConversation(title: "Empty", kind: .question, systemPrompt: "")
        context.insert(empty)
        let service = CoachService()
        service.recordUsage(ClaudeUsage(inputTokens: 10), model: "claude-sonnet-5-5", in: context)

        #expect(CoachScreen.isEmpty(empty))
        #expect(!service.isAnswering(in: empty))
        service.delete(empty, in: context)

        #expect(try context.fetchCount(FetchDescriptor<CoachConversation>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<CoachUsageRecord>()) == 1)
    }

    @Test func cacheOnlyRequestsAreRecorded() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        CoachService().recordUsage(ClaudeUsage(cacheReadInputTokens: 900), model: "claude-sonnet-5-5", in: context)
        CoachService().recordUsage(ClaudeUsage(), model: "claude-sonnet-5-5", in: context)

        #expect(try context.fetchCount(FetchDescriptor<CoachUsageRecord>()) == 1)
    }
}

// MARK: - Migration

@MainActor
struct SchemaMigrationTests {
    /// A store written by the shipped schema opens with the current one, conversations intact.
    @Test func version1StoreMigratesToCurrent() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Sweatbook.store")

        do {
            let schema = Schema(versionedSchema: SweatbookSchemaV1.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            container.mainContext.insert(SweatbookSchemaV1.CoachConversation(title: "Leg day", kindRaw: "workout", systemPrompt: "Coach"))
            try container.mainContext.save()
        }

        let schema = Schema(versionedSchema: SweatbookSchemaV2.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: SweatbookMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        )
        let conversations = try container.mainContext.fetch(FetchDescriptor<CoachConversation>())
        #expect(conversations.map(\.title) == ["Leg day"])
        #expect(conversations.first?.archivedAt == nil)
    }

    /// Usage stored without prices is frozen at the rates it was shown at, so its cost is unchanged.
    @Test func version2UsageGetsTheRatesItWasShownAt() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Sweatbook.store")

        do {
            let schema = Schema(versionedSchema: SweatbookSchemaV2.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            container.mainContext.insert(SweatbookSchemaV2.CoachUsageRecord(
                model: "global.anthropic.claude-opus-5-5",
                inputTokens: 1_000_000, outputTokens: 1_000_000, cacheReadTokens: 1_000_000, cacheWriteTokens: 1_000_000
            ))
            try container.mainContext.save()
        }

        let schema = Schema(versionedSchema: SweatbookSchemaV3.self)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: SweatbookMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url)
        )
        try UsagePricing.storeMissingPrices(container.mainContext)
        let records = try container.mainContext.fetch(FetchDescriptor<CoachUsageRecord>())
        let record = try #require(records.first)
        #expect(records.count == 1)
        #expect(record.rates == CoachPricing.Rates(input: 4, output: 20, cacheRead: 0.20, cacheWrite: 5))
        #expect(abs(CoachPricing.dollars(for: record) - (4 + 20 + 0.20 + 5)) < 1e-9)
    }

    @Test func storedPricesAreNeverOverwritten() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        let old = CoachPricing.Rates(input: 3, output: 15, cacheRead: 0.30, cacheWrite: 3.75)
        let record = CoachUsageRecord(model: "claude-sonnet-5-5", usage: ClaudeUsage(inputTokens: 10), rates: old)
        context.insert(record)

        try UsagePricing.storeMissingPrices(context)

        #expect(record.rates == old)
    }
}
