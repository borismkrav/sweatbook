import Foundation
import Observation

/// A conversation with Claude that can use the app's tools: the base for every agentic feature.
///
/// Each `send` streams Claude's reply, runs any tools it asks for, sends the results back, and
/// repeats until Claude finishes. The transcript is append-only and echoed to the API exactly as
/// received, which keeps thinking blocks valid and the prompt cache warm. If a turn fails, is
/// cancelled, or is declined, the transcript rolls back to how it was before `send`, so it is
/// always a valid conversation to continue from.
@Observable
final class ClaudeAgent {
    nonisolated enum Phase: Hashable, Sendable {
        case idle
        case responding
        case usingTools([String])
    }

    nonisolated struct Options: Hashable, Sendable {
        var model = CoachModelChoice.sonnet.modelID(for: .bedrock)
        /// Takes over, for the rest of the conversation, when `model` declines a request.
        /// Bedrock has no server-side fallback, so the agent retries on this model itself.
        var fallbackModel: String? = CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)
        var effort: ClaudeEffort = .medium
        var maxTokens = CoachSettings.defaultMaxTokens
        /// Upper bound on model calls per `send`, so a tool loop can't run away.
        var maxSteps = 20
    }

    nonisolated struct Reply: Hashable, Sendable {
        enum Ending: Hashable, Sendable {
            case finished
            /// Hit `maxTokens`; `text` is partial.
            case truncated
            /// Claude declined. The transcript is unchanged, so the person can rephrase.
            case refused(category: String?)
        }

        let text: String
        let ending: Ending
        /// The model that produced the reply.
        let model: String
        /// Tokens spent on this `send`, across every model call it made.
        let usage: ClaudeUsage
    }

    /// Everything needed to pick a conversation up again later, stored with it.
    nonisolated struct Snapshot: Hashable, Sendable, Codable {
        let transcript: [ClaudeMessage]
        let pendingToolResults: [ContentBlock]
        let model: String
    }

    // MARK: State

    private(set) var transcript: [ClaudeMessage] = []
    private(set) var phase: Phase = .idle
    /// Text of the reply currently streaming in, for live display.
    private(set) var streamingText = ""
    /// Tokens used across the whole conversation.
    private(set) var usage = ClaudeUsage()
    /// The model answering now; switches to the fallback after a refusal.
    private(set) var model: String

    @ObservationIgnored private let client: ClaudeClient
    @ObservationIgnored private let system: String?
    @ObservationIgnored private let tools: [String: any ClaudeTool]
    @ObservationIgnored private let toolDefinitions: [ClaudeToolDefinition]
    @ObservationIgnored private let options: Options
    /// Results for tool calls a truncated reply left unanswered; they lead the next user turn,
    /// because the API requires every tool call to be answered.
    @ObservationIgnored private var pendingToolResults: [ContentBlock] = []
    @ObservationIgnored private var turnUsage = ClaudeUsage()
    /// Where the current `send` begins in `transcript`; tool results before it are old enough to drop.
    @ObservationIgnored private var turnStart = 0
    /// Called once per model request with the tokens it was billed, including requests in a turn
    /// that later fails, is cancelled or is declined, so usage totals match the bill.
    @ObservationIgnored private let onUsage: (_ model: String, _ usage: ClaudeUsage) -> Void

    /// - Parameters:
    ///   - snapshot: A conversation saved earlier with `snapshot`, to continue from.
    ///   - onUsage: Receives each model request's billed tokens and the model that served it.
    init(
        client: ClaudeClient,
        system: String? = nil,
        tools: [any ClaudeTool] = [],
        options: Options = Options(),
        restoring snapshot: Snapshot? = nil,
        onUsage: @escaping (_ model: String, _ usage: ClaudeUsage) -> Void = { _, _ in }
    ) {
        self.onUsage = onUsage
        self.client = client
        self.system = system
        self.tools = Dictionary(tools.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        self.toolDefinitions = tools.map(\.definition)
        self.options = options
        self.model = snapshot?.model ?? options.model
        self.transcript = snapshot?.transcript ?? []
        self.pendingToolResults = snapshot?.pendingToolResults ?? []
    }

    var snapshot: Snapshot {
        Snapshot(transcript: transcript, pendingToolResults: pendingToolResults, model: model)
    }

    // MARK: Conversation

    func send(_ text: String) async throws -> Reply {
        guard phase == .idle else { throw ClaudeError.busy }
        phase = .responding
        turnUsage = ClaudeUsage()
        defer {
            phase = .idle
            streamingText = ""
        }

        let checkpoint = (transcript: transcript, pendingToolResults: pendingToolResults)
        turnStart = transcript.count
        transcript.append(ClaudeMessage(role: .user, content: pendingToolResults + [.text(text)]))
        pendingToolResults = []
        do {
            let reply = try await runUntilDone()
            if case .refused = reply.ending {
                (transcript, pendingToolResults) = checkpoint
            }
            return reply
        } catch {
            (transcript, pendingToolResults) = checkpoint
            throw error
        }
    }

    func startOver() {
        guard phase == .idle else { return }
        transcript = []
        pendingToolResults = []
        model = options.model
    }

    // MARK: Loop

    private func reply(text: String, ending: Reply.Ending, model: String) -> Reply {
        Reply(text: text, ending: ending, model: model, usage: turnUsage)
    }

    private func runUntilDone() async throws -> Reply {
        for _ in 0..<options.maxSteps {
            var response = try await respondFittingContext(using: model)
            if response.stopReason == .refusal, let fallback = options.fallbackModel, fallback != model {
                model = fallback
                response = try await respondFittingContext(using: fallback)
            }

            switch response.stopReason {
            case .refusal:
                return reply(text: "", ending: .refused(category: response.refusalCategory), model: response.model)
            case .maxTokens:
                transcript.append(response.message)
                pendingToolResults = Self.unansweredToolResults(in: response.content)
                return reply(text: response.message.text, ending: .truncated, model: response.model)
            case .toolUse:
                transcript.append(response.message)
                let results = await runTools(in: response.content)
                try Task.checkCancellation()
                guard !results.isEmpty else {
                    return reply(text: response.message.text, ending: .finished, model: response.model)
                }
                transcript.append(ClaudeMessage(role: .user, content: results))
            default:
                transcript.append(response.message)
                return reply(text: response.message.text, ending: .finished, model: response.model)
            }
        }
        throw ClaudeError.stepLimitReached
    }

    /// Every message resends the whole transcript, and tool results (a year of history, weeks of
    /// plan) are most of it. When the API says the prompt is too long, the results from earlier
    /// turns are dropped and the request is tried once more; the conversation text is kept.
    private func respondFittingContext(using model: String) async throws -> ClaudeResponse {
        do {
            return try await respond(using: model)
        } catch ClaudeError.invalidRequest(let message) where Self.isTooLong(message) && clearOldToolResults() {
            return try await respond(using: model)
        }
    }

    private static func isTooLong(_ message: String) -> Bool {
        ["too long", "too large", "context"].contains { message.localizedCaseInsensitiveContains($0) }
    }

    /// Returns whether anything was cleared, so a request that still fails isn't retried again.
    private func clearOldToolResults() -> Bool {
        var cleared = false
        for index in transcript.indices.prefix(turnStart) {
            let message = transcript[index]
            guard message.role == .user else { continue }
            let content = message.content.map { block in
                block.clearingToolResult().map { cleared = true; return $0 } ?? block
            }
            transcript[index] = ClaudeMessage(role: .user, content: content)
        }
        return cleared
    }

    private func respond(using model: String) async throws -> ClaudeResponse {
        phase = .responding
        streamingText = ""
        let request = ClaudeMessageRequest(
            model: model,
            maxTokens: options.maxTokens,
            system: system,
            messages: transcript,
            tools: toolDefinitions,
            effort: options.effort
        )
        // Tokens reported so far; counted on the way out if the request never completes.
        var reported = ClaudeUsage()
        var completed = false
        defer {
            if !completed, reported.totalTokens > 0 { onUsage(model, reported) }
        }
        for try await event in client.stream(request) {
            switch event {
            case .textDelta(let text):
                streamingText += text
            case .usage(let latest):
                reported = latest
            case .completed(let response):
                completed = true
                usage = usage + response.usage
                turnUsage = turnUsage + response.usage
                onUsage(response.model.isEmpty ? model : response.model, response.usage)
                return response
            }
        }
        // A cancelled consumer sees the stream end quietly; report that as cancellation, not a cut-off reply.
        try Task.checkCancellation()
        throw ClaudeError.streamInterrupted(String(localized: "The stream ended early."))
    }

    // MARK: Tools

    /// Runs every tool call in the reply concurrently and returns all results in call order,
    /// to be sent back together in one user message.
    private func runTools(in content: [ContentBlock]) async -> [ContentBlock] {
        let calls = content.compactMap(ToolCall.init)
        phase = .usingTools(calls.map(\.name))

        return await withTaskGroup(of: (Int, ContentBlock).self) { group in
            for (index, call) in calls.enumerated() {
                let tool = tools[call.name]
                group.addTask { (index, await Self.result(of: call, using: tool)) }
            }
            var results = [ContentBlock?](repeating: nil, count: calls.count)
            for await (index, result) in group {
                results[index] = result
            }
            return results.compactMap(\.self)
        }
    }

    private static func result(of call: ToolCall, using tool: (any ClaudeTool)?) async -> ContentBlock {
        guard let tool else {
            return .toolResult(toolUseID: call.id, content: "No tool named \(call.name) exists.", isError: true)
        }
        do {
            return .toolResult(toolUseID: call.id, content: try await tool.run(input: call.input))
        } catch {
            return .toolResult(toolUseID: call.id, content: error.localizedDescription, isError: true)
        }
    }

    private static func unansweredToolResults(in content: [ContentBlock]) -> [ContentBlock] {
        content.compactMap(ToolCall.init).map { call in
            .toolResult(
                toolUseID: call.id,
                content: "The reply reached its length limit before this tool could run.",
                isError: true
            )
        }
    }
}

// MARK: - Tool call

nonisolated private struct ToolCall: Sendable {
    let id: String
    let name: String
    let input: JSONValue

    init?(_ block: ContentBlock) {
        guard case .toolUse(let id, let name, let input) = block.kind else { return nil }
        self.id = id
        self.name = name
        self.input = input
    }
}
