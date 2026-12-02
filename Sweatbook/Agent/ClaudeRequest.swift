import Foundation

/// How much thinking and output Claude spends on a turn. Sonnet 5.5's API default is `.high`,
/// so the agent always sends its own choice.
nonisolated enum ClaudeEffort: String, Hashable, Sendable, Codable {
    case low, medium, high, xhigh, max
}

/// A tool as Claude sees it: a name, what it's for, and a JSON Schema for its input.
nonisolated struct ClaudeToolDefinition: Hashable, Sendable, Encodable {
    let name: String
    let description: String
    let inputSchema: JSONValue
    /// Set only on the wire copy of the last tool; see `ClaudeMessageRequest`.
    var cacheControl: JSONValue?

    private enum CodingKeys: String, CodingKey {
        case name, description
        case inputSchema = "input_schema"
        case cacheControl = "cache_control"
    }
}

/// One streamed Messages API request.
///
/// Thinking stays adaptive (Sonnet 5.5 rejects `disabled`) and sampling parameters are never
/// sent (current models reject them).
///
/// Prompt caching uses three explicit breakpoints (the API allows four): the last tool, the
/// system prompt, and the last block of the newest message. Tools and system change at
/// different rates from the conversation, so each keeps its own read point, and the moving
/// marker on the newest message lets every request in an agent loop read the whole prior
/// conversation from cache. Markers are added only on the wire, never to the stored
/// transcript, so replayed history stays byte-identical and old markers never pile up.
nonisolated struct ClaudeMessageRequest: Hashable, Sendable, Encodable {
    var model: String
    var maxTokens: Int
    var system: String?
    var messages: [ClaudeMessage]
    var tools: [ClaudeToolDefinition]
    var effort: ClaudeEffort

    private enum CodingKeys: String, CodingKey {
        case model, system, messages, tools, stream, thinking
        case maxTokens = "max_tokens"
        case outputConfig = "output_config"
    }

    /// Five-minute TTL, which `CoachPricing` prices cache writes at.
    static let cacheBreakpoint: JSONValue = ["type": "ephemeral"]

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(model, forKey: .model)
        try container.encode(maxTokens, forKey: .maxTokens)
        if let system, !system.isEmpty {
            try container.encode(Self.systemBlocks(system), forKey: .system)
        }
        try container.encode(Self.markingLastBlock(of: messages), forKey: .messages)
        if !tools.isEmpty {
            try container.encode(Self.markingLast(of: tools), forKey: .tools)
        }
        try container.encode(true, forKey: .stream)
        try container.encode(["type": "adaptive"] as JSONValue, forKey: .thinking)
        try container.encode(["effort": .string(effort.rawValue)] as JSONValue, forKey: .outputConfig)
    }

    // MARK: Cache breakpoints

    /// A plain string can't carry `cache_control`, so the system prompt goes as one text block.
    private static func systemBlocks(_ system: String) -> JSONValue {
        [["type": "text", "text": .string(system), "cache_control": cacheBreakpoint]]
    }

    private static func markingLast(of tools: [ClaudeToolDefinition]) -> [ClaudeToolDefinition] {
        guard var last = tools.last else { return tools }
        last.cacheControl = cacheBreakpoint
        return tools.dropLast() + [last]
    }

    private static func markingLastBlock(of messages: [ClaudeMessage]) -> [ClaudeMessage] {
        guard let last = messages.last, case .object(var block)? = last.content.last?.json else { return messages }
        block["cache_control"] = cacheBreakpoint
        let marked = ClaudeMessage(role: last.role, content: last.content.dropLast() + [ContentBlock(json: .object(block))])
        return messages.dropLast() + [marked]
    }
}
