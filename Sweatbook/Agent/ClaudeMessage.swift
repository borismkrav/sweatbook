import Foundation

// MARK: - Content block

/// One block of a Claude message, stored as the exact JSON the API sent or will receive.
///
/// Assistant blocks must go back to the API unchanged on later turns: thinking blocks carry a
/// signature tied to the conversation, and editing earlier history invalidates them. So the raw
/// JSON is the source of truth and `kind` is a read-only typed view over it.
nonisolated struct ContentBlock: Hashable, Sendable, Codable {
    let json: JSONValue

    init(json: JSONValue) {
        self.json = json
    }

    init(from decoder: any Decoder) throws {
        json = try JSONValue(from: decoder)
    }

    func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }

    // MARK: Typed view

    enum Kind: Hashable, Sendable {
        case text(String)
        case thinking
        case toolUse(id: String, name: String, input: JSONValue)
        case toolResult(toolUseID: String, isError: Bool)
        case other(type: String)
    }

    var type: String { json["type"]?.stringValue ?? "" }

    var kind: Kind {
        switch type {
        case "text":
            return .text(json["text"]?.stringValue ?? "")
        case "thinking", "redacted_thinking":
            return .thinking
        case "tool_use":
            return .toolUse(
                id: json["id"]?.stringValue ?? "",
                name: json["name"]?.stringValue ?? "",
                input: json["input"] ?? .object([:])
            )
        case "tool_result":
            return .toolResult(
                toolUseID: json["tool_use_id"]?.stringValue ?? "",
                isError: json["is_error"]?.boolValue ?? false
            )
        default:
            return .other(type: type)
        }
    }

    /// What a cleared tool result says, so Claude knows the data was dropped, not empty.
    static let clearedToolResultText = "Cleared to save space. Call the tool again if you need it."

    /// This block with its tool output replaced by `clearedToolResultText`; nil when it isn't a
    /// tool result or is already cleared. The tool call and its ID stay, which the API requires.
    func clearingToolResult() -> ContentBlock? {
        guard type == "tool_result", case .object(var object) = json,
              object["content"] != .string(Self.clearedToolResultText) else { return nil }
        object["content"] = .string(Self.clearedToolResultText)
        return ContentBlock(json: .object(object))
    }

    // MARK: Building

    static func text(_ text: String) -> ContentBlock {
        ContentBlock(json: ["type": "text", "text": .string(text)])
    }

    static func toolResult(toolUseID: String, content: String, isError: Bool = false) -> ContentBlock {
        var object: [String: JSONValue] = [
            "type": "tool_result",
            "tool_use_id": .string(toolUseID),
            "content": .string(content),
        ]
        if isError { object["is_error"] = true }
        return ContentBlock(json: .object(object))
    }
}

// MARK: - Message

/// One turn of a Claude conversation.
nonisolated struct ClaudeMessage: Hashable, Sendable, Codable {
    enum Role: String, Hashable, Sendable, Codable {
        case user
        case assistant
    }

    let role: Role
    let content: [ContentBlock]

    static func user(_ text: String) -> ClaudeMessage {
        ClaudeMessage(role: .user, content: [.text(text)])
    }

    /// All text blocks joined, which is what a person reads as the reply.
    var text: String {
        content.compactMap { block in
            if case .text(let text) = block.kind { text } else { nil }
        }
        .joined()
    }
}

// MARK: - Response

/// Why Claude stopped generating. Unknown values are kept so new API reasons don't crash decoding.
nonisolated enum ClaudeStopReason: Hashable, Sendable {
    case endTurn
    case toolUse
    case maxTokens
    case stopSequence
    case refusal
    case pauseTurn
    case other(String)

    init(_ rawValue: String) {
        switch rawValue {
        case "end_turn": self = .endTurn
        case "tool_use": self = .toolUse
        case "max_tokens": self = .maxTokens
        case "stop_sequence": self = .stopSequence
        case "refusal": self = .refusal
        case "pause_turn": self = .pauseTurn
        default: self = .other(rawValue)
        }
    }
}

nonisolated struct ClaudeUsage: Hashable, Sendable {
    var inputTokens = 0
    var outputTokens = 0
    var cacheReadInputTokens = 0
    var cacheCreationInputTokens = 0

    var totalTokens: Int { inputTokens + outputTokens + cacheReadInputTokens + cacheCreationInputTokens }

    static func + (lhs: ClaudeUsage, rhs: ClaudeUsage) -> ClaudeUsage {
        ClaudeUsage(
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheReadInputTokens: lhs.cacheReadInputTokens + rhs.cacheReadInputTokens,
            cacheCreationInputTokens: lhs.cacheCreationInputTokens + rhs.cacheCreationInputTokens
        )
    }
}

/// A complete assistant message assembled from the stream.
nonisolated struct ClaudeResponse: Hashable, Sendable {
    let id: String
    let model: String
    let content: [ContentBlock]
    let stopReason: ClaudeStopReason
    /// Set only when `stopReason` is `.refusal`, e.g. "cyber" or "bio".
    let refusalCategory: String?
    let usage: ClaudeUsage

    var message: ClaudeMessage { ClaudeMessage(role: .assistant, content: content) }
}
