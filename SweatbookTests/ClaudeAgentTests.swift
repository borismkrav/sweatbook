import Foundation
import Testing
@testable import Sweatbook

// MARK: - Stream assembly

struct ClaudeStreamAccumulatorTests {
    @Test func assemblesThinkingSignatureAndToolInput() throws {
        let response = try Fixture.assemble(Fixture.toolUseTurn)

        #expect(response.id == "msg_tool")
        #expect(response.stopReason == .toolUse)
        #expect(response.usage == ClaudeUsage(inputTokens: 120, outputTokens: 40, cacheReadInputTokens: 0, cacheCreationInputTokens: 0))
        #expect(response.content.count == 2)
        // Empty thinking text still carries a signature that must be replayed byte for byte.
        #expect(response.content[0].json == ["type": "thinking", "thinking": "", "signature": "sig/abc+=="])
        #expect(response.content[1].kind == .toolUse(id: "toolu_1", name: "last_workout", input: ["exercise": "Squat"]))
    }

    @Test func streamsTextDeltas() throws {
        var accumulator = ClaudeStreamAccumulator()
        var streamed = ""
        for line in Fixture.textTurn(text: ["Your last ", "squat was 85 kg."]) {
            streamed += try accumulator.consume(line: line) ?? ""
        }
        let response = try accumulator.response()

        #expect(streamed == "Your last squat was 85 kg.")
        #expect(response.message.text == "Your last squat was 85 kg.")
        #expect(response.stopReason == .endTurn)
    }

    @Test func midStreamErrorEventThrows() {
        var accumulator = ClaudeStreamAccumulator()
        let line = Fixture.dataLine(["type": "error", "error": ["type": "overloaded_error", "message": "Overloaded"]])
        #expect(throws: ClaudeError.overloaded) { try accumulator.consume(line: line) }
    }

    @Test func streamEndingBeforeMessageStopIsInterrupted() throws {
        var accumulator = ClaudeStreamAccumulator()
        for line in Fixture.textTurn(text: ["Hi"]).dropLast(3) {
            _ = try accumulator.consume(line: line)
        }
        #expect(throws: ClaudeError.self) { try accumulator.response() }
    }

    @Test func refusalCarriesCategory() throws {
        let response = try Fixture.assemble(Fixture.refusalTurn)
        #expect(response.stopReason == .refusal)
        #expect(response.refusalCategory == "cyber")
    }
}

// MARK: - Client

struct ClaudeClientTests {
    @Test func requestTargetsBedrockRuntimeWithAPIKeyHeader() throws {
        let client = try ClaudeClient(apiKey: " bedrock-key \n", transport: MockTransport([]))
        let request = try client.makeURLRequest(for: Fixture.request())

        #expect(request.url?.absoluteString == "https://bedrock-runtime.us-east-1.amazonaws.com/anthropic/v1/messages")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "bedrock-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.value(forHTTPHeaderField: "authorization") == nil)
    }

    @Test func anthropicProviderTargetsTheAnthropicAPIWithTheSameHeaders() throws {
        let client = try ClaudeClient(apiKey: "sk-ant-key", provider: .anthropic, transport: MockTransport([]))
        let request = try client.makeURLRequest(for: Fixture.request())

        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-ant-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
    }

    @Test func modelIDsDependOnProvider() {
        #expect(CoachModelChoice.sonnet.modelID(for: .anthropic) == "claude-sonnet-5-5")
        #expect(CoachModelChoice.sonnet.modelID(for: .bedrock) == "global.anthropic.claude-sonnet-5-5")
        #expect(CoachModelChoice.opus.fallbackModelID(for: .bedrock) == "global.anthropic.claude-opus-4-8")
        #expect(CoachModelChoice.haiku.fallbackModelID(for: .anthropic) == nil)
    }

    @Test func baseModelIDStripsAnyProviderPrefix() {
        #expect(CoachModelChoice.baseModelID("global.anthropic.claude-sonnet-5-5") == "claude-sonnet-5-5")
        #expect(CoachModelChoice.baseModelID("anthropic.claude-sonnet-5-5") == "claude-sonnet-5-5")
        #expect(CoachModelChoice.baseModelID("claude-sonnet-5-5") == "claude-sonnet-5-5")
    }

    @Test func bodyUsesAdaptiveThinkingAndEffort() throws {
        let client = try ClaudeClient(apiKey: "key", transport: MockTransport([]))
        let body = try JSONValue.decode(try #require(client.makeURLRequest(for: Fixture.request()).httpBody))

        #expect(body["model"] == "global.anthropic.claude-sonnet-5-5")
        #expect(body["stream"] == true)
        #expect(body["thinking"] == ["type": "adaptive"])
        #expect(body["output_config"] == ["effort": "medium"])
        #expect(body["tools"] == nil)
        for forbidden in ["temperature", "top_p", "top_k", "fallbacks"] {
            #expect(body[forbidden] == nil)
        }
    }

    @Test func cacheBreakpointsFollowTheLastToolTheSystemPromptAndTheNewestMessage() throws {
        let client = try ClaudeClient(apiKey: "key", transport: MockTransport([]))
        var request = Fixture.request()
        request.tools = [
            ClaudeToolDefinition(name: "first", description: "One", inputSchema: ["type": "object"]),
            ClaudeToolDefinition(name: "last", description: "Two", inputSchema: ["type": "object"]),
        ]
        request.messages = [.user("Hi"), ClaudeMessage(role: .assistant, content: [.text("Hello")]), .user("Plan my week")]
        let body = try JSONValue.decode(try #require(client.makeURLRequest(for: request).httpBody))
        let breakpoint: JSONValue = ["type": "ephemeral"]

        #expect(body["cache_control"] == nil)
        #expect(body["system"] == [["type": "text", "text": "You are a strength coach.", "cache_control": breakpoint]])
        let tools = try #require(body["tools"]?.arrayValue)
        #expect(tools.map { $0["cache_control"] } == [nil, breakpoint])
        let messages = try #require(body["messages"]?.arrayValue)
        #expect(messages[0] == ["role": "user", "content": [["type": "text", "text": "Hi"]]])
        #expect(messages[1] == ["role": "assistant", "content": [["type": "text", "text": "Hello"]]])
        #expect(messages[2] == ["role": "user", "content": [["type": "text", "text": "Plan my week", "cache_control": breakpoint]]])
    }

    @Test func emptySystemPromptIsLeftOut() throws {
        let client = try ClaudeClient(apiKey: "key", transport: MockTransport([]))
        var request = Fixture.request()
        request.system = ""
        let body = try JSONValue.decode(try #require(client.makeURLRequest(for: request).httpBody))

        #expect(body["system"] == nil)
    }

    @Test func rejectsMissingKey() {
        #expect(throws: ClaudeError.missingAPIKey) {
            try ClaudeClient(apiKey: "  ")
        }
    }

    @Test func mapsHTTPStatusToTypedErrors() {
        #expect(ClaudeError(statusCode: 401, message: nil, retryAfter: nil) == .unauthorized)
        #expect(ClaudeError(statusCode: 403, message: "No access", retryAfter: nil) == .unauthorized)
        #expect(ClaudeError(statusCode: 404, message: nil, retryAfter: nil) == .notFound(nil))
        #expect(ClaudeError(statusCode: 404, message: "No access", retryAfter: nil).recoverySuggestion == "No access")
        #expect(ClaudeError(statusCode: 429, message: nil, retryAfter: .seconds(3)) == .rateLimited(retryAfter: .seconds(3)))
        #expect(ClaudeError(statusCode: 529, message: nil, retryAfter: nil) == .overloaded)
        #expect(ClaudeError(statusCode: 400, message: "Bad", retryAfter: nil) == .invalidRequest("Bad"))
        #expect(!ClaudeError.unauthorized.isRetryable)
        #expect(ClaudeError.server(statusCode: 502).isRetryable)
    }

    @Test func retriesTransientFailureBeforeStreaming() async throws {
        let transport = MockTransport([
            .status(529, body: #"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#),
            .stream(Fixture.textTurn(text: ["Done"])),
        ])
        let client = try ClaudeClient(apiKey: "key", transport: transport, maxRetries: 1)

        var response: ClaudeResponse?
        for try await event in client.stream(Fixture.request()) {
            if case .completed(let completed) = event { response = completed }
        }

        #expect(response?.message.text == "Done")
        #expect(await transport.requestCount == 2)
    }

    @Test func surfacesAuthFailureWithoutRetrying() async throws {
        let transport = MockTransport([.status(403, body: #"{"message":"Invalid token"}"#)])
        let client = try ClaudeClient(apiKey: "key", transport: transport)

        await #expect(throws: ClaudeError.unauthorized) {
            for try await _ in client.stream(Fixture.request()) {}
        }
        #expect(await transport.requestCount == 1)
    }

    @Test func longRetryAfterIsSurfacedInsteadOfWaitedOut() async throws {
        let transport = MockTransport([.status(429, body: "{}", headers: ["retry-after": "600"])])
        let client = try ClaudeClient(apiKey: "key", transport: transport, maxRetries: 2)

        await #expect(throws: ClaudeError.rateLimited(retryAfter: .seconds(600))) {
            for try await _ in client.stream(Fixture.request()) {}
        }
        #expect(await transport.requestCount == 1)
    }
}

// MARK: - Agent

@MainActor
struct ClaudeAgentTests {
    @Test func runsToolAndEchoesAssistantTurnUnchanged() async throws {
        let transport = MockTransport([.stream(Fixture.toolUseTurn), .stream(Fixture.textTurn(text: ["85 kg × 5."]))])
        let tool = LastWorkoutTool()
        let agent = try Fixture.agent(transport, tools: [tool])

        let reply = try await agent.send("What was my last squat?")

        #expect(reply.text == "85 kg × 5.")
        #expect(reply.ending == .finished)
        #expect(reply.model == CoachModelChoice.sonnet.modelID(for: .bedrock))
        #expect(reply.usage.outputTokens == 52)
        #expect(tool.inputs == [["exercise": "Squat"]])
        #expect(agent.transcript.map(\.role) == [.user, .assistant, .user, .assistant])
        #expect(agent.phase == .idle)
        #expect(agent.usage.outputTokens == 52)

        let messages = try #require(await transport.body(at: 1)["messages"]?.arrayValue)
        let assembled = try Fixture.assemble(Fixture.toolUseTurn)
        #expect(messages[1] == ["role": "assistant", "content": .array(assembled.content.map(\.json))])
        // The newest message carries the moving cache breakpoint; earlier ones are sent as stored.
        #expect(messages[0] == ["role": "user", "content": [["type": "text", "text": "What was my last squat?"]]])
        #expect(messages[2] == [
            "role": "user",
            "content": [[
                "type": "tool_result", "tool_use_id": "toolu_1", "content": "Squat: 85 kg × 5",
                "cache_control": ["type": "ephemeral"],
            ]],
        ])
        #expect(agent.transcript.allSatisfy { message in message.content.allSatisfy { $0.json["cache_control"] == nil } })
    }

    @Test func unknownToolIsReportedToClaudeAsError() async throws {
        let transport = MockTransport([.stream(Fixture.toolUseTurn), .stream(Fixture.textTurn(text: ["Sorry."]))])
        let agent = try Fixture.agent(transport)

        _ = try await agent.send("What was my last squat?")

        let result = try #require(await transport.body(at: 1)["messages"]?.arrayValue?[2]["content"]?.arrayValue?.first)
        #expect(result["is_error"] == true)
        #expect(result["tool_use_id"] == "toolu_1")
    }

    @Test func tooLongPromptClearsToolResultsFromEarlierTurnsAndRetriesOnce() async throws {
        let transport = MockTransport([
            .stream(Fixture.toolUseTurn), .stream(Fixture.textTurn(text: ["85 kg × 5."])),
            .status(400, body: #"{"type":"error","error":{"type":"invalid_request_error","message":"prompt is too long: 250000 tokens > 200000 maximum"}}"#),
            .stream(Fixture.textTurn(text: ["Still here."])),
        ])
        let agent = try Fixture.agent(transport, tools: [LastWorkoutTool()])
        _ = try await agent.send("What was my last squat?")

        let reply = try await agent.send("And before that?")

        #expect(reply.text == "Still here.")
        #expect(await transport.requestCount == 4)
        let messages = try #require(await transport.body(at: 3)["messages"]?.arrayValue)
        let result = try #require(messages[2]["content"]?.arrayValue?.first)
        #expect(result["tool_use_id"] == "toolu_1")
        #expect(result["content"] == .string(ContentBlock.clearedToolResultText))
        // The assistant turn that made the call is untouched.
        let assembled = try Fixture.assemble(Fixture.toolUseTurn)
        #expect(messages[1] == ["role": "assistant", "content": .array(assembled.content.map(\.json))])
    }

    @Test func tooLongPromptWithNothingToClearFailsWithoutRetrying() async throws {
        let transport = MockTransport([.status(400, body: #"{"message":"Input is too long for requested model"}"#)])
        let agent = try Fixture.agent(transport)

        await #expect(throws: ClaudeError.invalidRequest("Input is too long for requested model")) {
            _ = try await agent.send("Hi")
        }
        #expect(await transport.requestCount == 1)
    }

    @Test func refusalSwitchesToFallbackModelForTheRestOfTheConversation() async throws {
        let transport = MockTransport([
            .stream(Fixture.refusalTurn),
            .stream(Fixture.textTurn(text: ["Here you go."], model: CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)!)),
            .stream(Fixture.textTurn(text: ["Again."], model: CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)!)),
        ])
        let agent = try Fixture.agent(transport)

        let reply = try await agent.send("Hello")
        _ = try await agent.send("Once more")

        #expect(reply.model == CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)!)
        #expect(agent.model == CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)!)
        #expect(try await transport.body(at: 1)["model"] == .string(CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)!))
        #expect(try await transport.body(at: 2)["model"] == .string(CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)!))
        #expect(agent.transcript.count == 4)
    }

    @Test func refusalWithoutFallbackLeavesTranscriptUnchanged() async throws {
        var options = ClaudeAgent.Options()
        options.fallbackModel = nil
        let agent = try Fixture.agent(MockTransport([.stream(Fixture.refusalTurn)]), options: options)

        let reply = try await agent.send("Hello")

        #expect(reply.ending == .refused(category: "cyber"))
        #expect(agent.transcript.isEmpty)
    }

    @Test func failureMidLoopRollsBackToLastValidConversation() async throws {
        let transport = MockTransport([.stream(Fixture.toolUseTurn), .status(401, body: "{}")])
        let agent = try Fixture.agent(transport, tools: [LastWorkoutTool()])

        await #expect(throws: ClaudeError.unauthorized) {
            try await agent.send("What was my last squat?")
        }
        #expect(agent.transcript.isEmpty)
        #expect(agent.phase == .idle)
    }

    @Test func cancellingSendThrowsCancellationAndRollsBack() async throws {
        let transport = MockTransport([.hang])
        let agent = try Fixture.agent(transport)

        let sending = Task { try await agent.send("Hello") }
        while await transport.requestCount == 0 {
            await Task.yield()
        }
        sending.cancel()

        await #expect(throws: CancellationError.self) { try await sending.value }
        #expect(agent.transcript.isEmpty)
        #expect(agent.phase == .idle)
    }

    @Test func truncatedToolCallIsAnsweredAtTheStartOfTheNextTurn() async throws {
        let transport = MockTransport([.stream(Fixture.truncatedToolUseTurn), .stream(Fixture.textTurn(text: ["OK."]))])
        let tool = LastWorkoutTool()
        let agent = try Fixture.agent(transport, tools: [tool])

        let first = try await agent.send("Plan my week")
        _ = try await agent.send("Shorter, please")

        #expect(first.ending == .truncated)
        #expect(tool.inputs.isEmpty)
        let lastUser = try #require(await transport.body(at: 1)["messages"]?.arrayValue?.last?["content"]?.arrayValue)
        #expect(lastUser.count == 2)
        #expect(lastUser[0]["type"] == "tool_result")
        #expect(lastUser[0]["is_error"] == true)
        #expect(lastUser[1] == ["type": "text", "text": "Shorter, please", "cache_control": ["type": "ephemeral"]])
    }
}

@MainActor
struct ClaudeAgentSnapshotTests {
    @Test func restoredAgentContinuesTheSameConversation() async throws {
        let transport = MockTransport([.stream(Fixture.textTurn(text: ["Hi."])), .stream(Fixture.textTurn(text: ["Again."]))])
        let first = try Fixture.agent(transport)
        _ = try await first.send("Hello")

        let data = try JSONEncoder().encode(first.snapshot)
        let snapshot = try JSONDecoder().decode(ClaudeAgent.Snapshot.self, from: data)
        let client = try ClaudeClient(apiKey: "key", transport: transport, maxRetries: 0)
        let restored = ClaudeAgent(client: client, system: "You are a strength coach.", restoring: snapshot)
        _ = try await restored.send("Once more")

        #expect(restored.transcript.count == 4)
        let messages = try #require(await transport.body(at: 1)["messages"]?.arrayValue)
        #expect(messages.count == 3)
        #expect(messages[1]["role"] == "assistant")
    }
}

// MARK: - Usage

/// Every request is billed, so every request is counted: once each, under the model that served it,
/// even when the turn around it fails, is cancelled or is declined.
@MainActor
struct ClaudeAgentUsageTests {
    @Test func eachModelRequestIsReportedOnce() async throws {
        let log = UsageLog()
        let transport = MockTransport([.stream(Fixture.toolUseTurn), .stream(Fixture.textTurn(text: ["85 kg × 5."]))])
        let agent = try Fixture.agent(transport, tools: [LastWorkoutTool()], usage: log)

        _ = try await agent.send("What was my last squat?")

        #expect(log.entries.map(\.usage.outputTokens) == [40, 12])
        #expect(log.entries.map(\.usage.inputTokens) == [120, 120])
    }

    @Test func requestsBeforeAFailureAreStillCounted() async throws {
        let log = UsageLog()
        let transport = MockTransport([.stream(Fixture.toolUseTurn), .status(401, body: "{}")])
        let agent = try Fixture.agent(transport, tools: [LastWorkoutTool()], usage: log)

        await #expect(throws: ClaudeError.unauthorized) { try await agent.send("What was my last squat?") }

        #expect(log.entries.map(\.usage) == [ClaudeUsage(inputTokens: 120, outputTokens: 40)])
    }

    @Test func refusalAndFallbackAreCountedUnderTheirOwnModels() async throws {
        let log = UsageLog()
        let fallback = CoachModelChoice.sonnet.fallbackModelID(for: .bedrock)!
        let transport = MockTransport([.stream(Fixture.refusalTurn), .stream(Fixture.textTurn(text: ["Sure."], model: fallback))])
        let agent = try Fixture.agent(transport, usage: log)

        _ = try await agent.send("Hello")

        #expect(log.entries.map(\.model) == [CoachModelChoice.sonnet.modelID(for: .bedrock), fallback])
        #expect(log.entries.map(\.usage.inputTokens) == [120, 120])
    }

    @Test func cancelledRequestCountsTheTokensReportedSoFar() async throws {
        let log = UsageLog()
        let transport = MockTransport([.hang])
        let agent = try Fixture.agent(transport, usage: log)

        let sending = Task { try await agent.send("Hello") }
        while await transport.requestCount == 0 {
            await Task.yield()
        }
        // Let `message_start` and its usage reach the agent before the person leaves.
        try await Task.sleep(for: .milliseconds(100))
        sending.cancel()
        _ = try? await sending.value

        #expect(log.entries.map(\.usage) == [ClaudeUsage(inputTokens: 120, outputTokens: 1)])
    }
}

// MARK: - Test doubles

@MainActor
private final class UsageLog {
    struct Entry {
        let model: String
        let usage: ClaudeUsage
    }

    var entries: [Entry] = []
}

private actor MockTransport: ClaudeTransport {
    enum Scripted: Sendable {
        case stream([String])
        case status(Int, body: String, headers: [String: String] = [:])
        /// A stream that stays open until the consumer cancels.
        case hang
    }

    private var scripted: [Scripted]
    private var requests: [URLRequest] = []
    private var openContinuations: [AsyncThrowingStream<String, any Error>.Continuation] = []

    init(_ scripted: [Scripted]) {
        self.scripted = scripted
    }

    var requestCount: Int { requests.count }

    func body(at index: Int) throws -> JSONValue {
        try JSONValue.decode(try #require(requests[index].httpBody))
    }

    func send(_ request: URLRequest) async throws -> ClaudeHTTPResponse {
        requests.append(request)
        guard !scripted.isEmpty else { throw URLError(.badServerResponse) }
        switch scripted.removeFirst() {
        case .stream(let lines):
            return ClaudeHTTPResponse(statusCode: 200, headers: [:], lines: Self.stream(lines))
        case .status(let code, let body, let headers):
            return ClaudeHTTPResponse(
                statusCode: code,
                headers: headers.merging(["request-id": "req_test"], uniquingKeysWith: { first, _ in first }),
                lines: Self.stream([body])
            )
        case .hang:
            let (lines, continuation) = AsyncThrowingStream<String, any Error>.makeStream()
            openContinuations.append(continuation)
            continuation.yield(Fixture.dataLine(Fixture.start(id: "msg_hang")))
            return ClaudeHTTPResponse(statusCode: 200, headers: [:], lines: lines)
        }
    }

    private static func stream(_ lines: [String]) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            lines.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}

@MainActor
private final class LastWorkoutTool: ClaudeTool {
    private(set) var inputs: [JSONValue] = []

    let name = "last_workout"
    let description = "Returns the person's most recent set of an exercise."
    let inputSchema: JSONValue = [
        "type": "object",
        "properties": ["exercise": ["type": "string"]],
        "required": ["exercise"],
    ]

    func run(input: JSONValue) async throws -> String {
        inputs.append(input)
        return "Squat: 85 kg × 5"
    }
}

// MARK: - Fixtures

/// Recorded-shape SSE streams, including the `event:` and blank lines the real stream sends.
private enum Fixture {
    static func request() -> ClaudeMessageRequest {
        ClaudeMessageRequest(
            model: CoachModelChoice.sonnet.modelID(for: .bedrock),
            maxTokens: 64_000,
            system: "You are a strength coach.",
            messages: [.user("Hi")],
            tools: [],
            effort: .medium
        )
    }

    @MainActor
    static func agent(
        _ transport: MockTransport,
        tools: [any ClaudeTool] = [],
        options: ClaudeAgent.Options = .init(),
        usage: UsageLog? = nil
    ) throws -> ClaudeAgent {
        let client = try ClaudeClient(apiKey: "key", transport: transport, maxRetries: 0)
        return ClaudeAgent(client: client, system: "You are a strength coach.", tools: tools, options: options) { model, spent in
            usage?.entries.append(UsageLog.Entry(model: model, usage: spent))
        }
    }

    static func assemble(_ lines: [String]) throws -> ClaudeResponse {
        var accumulator = ClaudeStreamAccumulator()
        for line in lines {
            _ = try accumulator.consume(line: line)
        }
        return try accumulator.response()
    }

    static func dataLine(_ event: JSONValue) -> String {
        let data = (try? JSONValue.makeEncoder().encode(event)) ?? Data()
        return "data: " + String(decoding: data, as: UTF8.self)
    }

    static func sse(_ events: [JSONValue]) -> [String] {
        events.flatMap { event in
            ["event: \(event["type"]?.stringValue ?? "")", dataLine(event), ""]
        }
    }

    static func start(id: String, model: String = CoachModelChoice.sonnet.modelID(for: .bedrock)) -> JSONValue {
        [
            "type": "message_start",
            "message": [
                "id": .string(id), "type": "message", "role": "assistant", "model": .string(model),
                "content": [], "usage": ["input_tokens": 120, "output_tokens": 1],
            ],
        ]
    }

    static func end(_ stopReason: String, outputTokens: Int) -> [JSONValue] {
        [
            ["type": "message_delta", "delta": ["stop_reason": .string(stopReason)], "usage": ["output_tokens": .integer(outputTokens)]],
            ["type": "message_stop"],
        ]
    }

    static let toolUseTurn = sse([
        start(id: "msg_tool"),
        ["type": "content_block_start", "index": 0, "content_block": ["type": "thinking", "thinking": "", "signature": ""]],
        ["type": "ping"],
        ["type": "content_block_delta", "index": 0, "delta": ["type": "signature_delta", "signature": "sig/abc+=="]],
        ["type": "content_block_stop", "index": 0],
        ["type": "content_block_start", "index": 1, "content_block": ["type": "tool_use", "id": "toolu_1", "name": "last_workout", "input": [:]]],
        ["type": "content_block_delta", "index": 1, "delta": ["type": "input_json_delta", "partial_json": "{\"exer"]],
        ["type": "content_block_delta", "index": 1, "delta": ["type": "input_json_delta", "partial_json": "cise\": \"Squat\"}"]],
        ["type": "content_block_stop", "index": 1],
    ] + end("tool_use", outputTokens: 40))

    static let truncatedToolUseTurn = sse([
        start(id: "msg_cut"),
        ["type": "content_block_start", "index": 0, "content_block": ["type": "tool_use", "id": "toolu_cut", "name": "last_workout", "input": [:]]],
        ["type": "content_block_delta", "index": 0, "delta": ["type": "input_json_delta", "partial_json": "{\"exer"]],
        ["type": "content_block_stop", "index": 0],
    ] + end("max_tokens", outputTokens: 64_000))

    static let refusalTurn = sse([
        start(id: "msg_refused"),
        ["type": "message_delta", "delta": ["stop_reason": "refusal", "stop_details": ["type": "refusal", "category": "cyber"]], "usage": ["output_tokens": 0]],
        ["type": "message_stop"],
    ])

    static func textTurn(text fragments: [String], model: String = CoachModelChoice.sonnet.modelID(for: .bedrock)) -> [String] {
        sse(
            [start(id: "msg_text", model: model), ["type": "content_block_start", "index": 0, "content_block": ["type": "text", "text": ""]]]
                + fragments.map { ["type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": .string($0)]] }
                + [["type": "content_block_stop", "index": 0]]
                + end("end_turn", outputTokens: 12)
        )
    }
}
