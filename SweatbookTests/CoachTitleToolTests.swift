import Foundation
import SwiftData
import Testing
@testable import Sweatbook

/// Coach's `set_title` tool: names a conversation from its first reply, once.
@MainActor
struct CoachTitleToolTests {
    private func conversation(in fixture: TrainingFixture) throws -> CoachConversation {
        let conversation = CoachConversation(title: "can you make me a quick leg day for tomorrow", kind: .question, systemPrompt: "")
        fixture.context.insert(conversation)
        try fixture.context.save()
        return conversation
    }

    @Test func namesTheConversationDuringTheFirstReply() async throws {
        let fixture = try TrainingFixture()
        let conversation = try conversation(in: fixture)
        let tool = TitleTool(context: fixture.context, conversation: conversation.persistentModelID)

        _ = try await tool.run(input: ["title": "  Quick leg day\nfor tomorrow  "])

        #expect(conversation.title == "Quick leg day", "Only the first line, trimmed")
    }

    @Test func keepsTheTitleOnceTheFirstReplyIsSaved() async throws {
        let fixture = try TrainingFixture()
        let conversation = try conversation(in: fixture)
        conversation.title = "Quick leg day"
        conversation.snapshotData = Data("{}".utf8)
        let tool = TitleTool(context: fixture.context, conversation: conversation.persistentModelID)

        await #expect(throws: (any Error).self) { try await tool.run(input: ["title": "Something else"]) }
        #expect(conversation.title == "Quick leg day")
    }

    @Test func rejectsAnEmptyTitle() async throws {
        let fixture = try TrainingFixture()
        let conversation = try conversation(in: fixture)
        let tool = TitleTool(context: fixture.context, conversation: conversation.persistentModelID)

        await #expect(throws: (any Error).self) { try await tool.run(input: ["title": "   "]) }
        #expect(conversation.title == "can you make me a quick leg day for tomorrow")
    }
}
