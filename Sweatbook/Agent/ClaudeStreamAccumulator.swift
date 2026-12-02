import Foundation

/// Progress a caller can show while a reply streams in.
nonisolated enum ClaudeStreamEvent: Hashable, Sendable {
    case textDelta(String)
    /// Tokens billed so far for this request, sent whenever the server reports them, so a reply
    /// that is cancelled or cut off midway can still be counted.
    case usage(ClaudeUsage)
    case completed(ClaudeResponse)
}

/// Builds a `ClaudeResponse` from the Messages API's server-sent events, one `data:` line at a time.
///
/// Dispatches on each event's JSON `type`, not on SSE blank-line framing, because line readers
/// such as `URLSession.AsyncBytes.lines` drop empty lines. Blocks are kept as raw JSON objects
/// and deltas are applied in place, so fields this app doesn't model are preserved verbatim.
nonisolated struct ClaudeStreamAccumulator {
    private var id = ""
    private var model = ""
    private var blocks: [Int: [String: JSONValue]] = [:]
    private var partialToolInput: [Int: String] = [:]
    private var stopReason: ClaudeStopReason?
    private var refusalCategory: String?
    private(set) var usage = ClaudeUsage()
    private(set) var isComplete = false

    /// Consumes one line of the stream and returns any text to show right away.
    mutating func consume(line: String) throws(ClaudeError) -> String? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst("data:".count).drop(while: { $0 == " " })
        let event: JSONValue
        do {
            event = try JSONValue.decode(Data(payload.utf8))
        } catch {
            throw .malformedResponse
        }
        return try apply(event)
    }

    /// The finished message. Throws if the stream ended before `message_stop`.
    func response() throws(ClaudeError) -> ClaudeResponse {
        guard isComplete, let stopReason else {
            throw .streamInterrupted(String(localized: "The stream ended early."))
        }
        let content = blocks.keys.sorted().compactMap { blocks[$0] }.map { ContentBlock(json: .object($0)) }
        return ClaudeResponse(
            id: id,
            model: model,
            content: content,
            stopReason: stopReason,
            refusalCategory: refusalCategory,
            usage: usage
        )
    }

    // MARK: Events

    private mutating func apply(_ event: JSONValue) throws(ClaudeError) -> String? {
        switch event["type"]?.stringValue {
        case "message_start":
            guard let message = event["message"] else { throw .malformedResponse }
            id = message["id"]?.stringValue ?? ""
            model = message["model"]?.stringValue ?? ""
            mergeUsage(message["usage"])
        case "content_block_start":
            guard let index = event["index"]?.intValue, let block = event["content_block"]?.objectValue else {
                throw .malformedResponse
            }
            blocks[index] = block
        case "content_block_delta":
            guard let index = event["index"]?.intValue, let delta = event["delta"] else {
                throw .malformedResponse
            }
            return applyDelta(delta, at: index)
        case "content_block_stop":
            guard let index = event["index"]?.intValue else { throw .malformedResponse }
            finishToolInput(at: index)
        case "message_delta":
            if let reason = event["delta"]?["stop_reason"]?.stringValue {
                stopReason = ClaudeStopReason(reason)
            }
            let stopDetails = event["delta"]?["stop_details"] ?? event["stop_details"]
            refusalCategory = stopDetails?["category"]?.stringValue
            mergeUsage(event["usage"])
        case "message_stop":
            isComplete = true
        case "error":
            throw ClaudeError(
                streamErrorType: event["error"]?["type"]?.stringValue ?? "",
                message: event["error"]?["message"]?.stringValue ?? ""
            )
        default:
            // `ping` and event types added after this was written carry nothing to assemble.
            break
        }
        return nil
    }

    private mutating func applyDelta(_ delta: JSONValue, at index: Int) -> String? {
        switch delta["type"]?.stringValue {
        case "text_delta":
            let text = delta["text"]?.stringValue ?? ""
            append(text, to: "text", at: index)
            return text
        case "thinking_delta":
            append(delta["thinking"]?.stringValue ?? "", to: "thinking", at: index)
        case "signature_delta":
            append(delta["signature"]?.stringValue ?? "", to: "signature", at: index)
        case "input_json_delta":
            partialToolInput[index, default: ""] += delta["partial_json"]?.stringValue ?? ""
        case "citations_delta":
            if let citation = delta["citation"] {
                let existing = blocks[index]?["citations"]?.arrayValue ?? []
                blocks[index]?["citations"] = .array(existing + [citation])
            }
        default:
            break
        }
        return nil
    }

    private mutating func append(_ fragment: String, to key: String, at index: Int) {
        let existing = blocks[index]?[key]?.stringValue ?? ""
        blocks[index]?[key] = .string(existing + fragment)
    }

    /// Tool input arrives as JSON fragments and is only valid once the block closes.
    /// Input cut off by `max_tokens` won't parse; the block keeps its empty starting input
    /// and the agent never runs it.
    private mutating func finishToolInput(at index: Int) {
        guard let json = partialToolInput.removeValue(forKey: index) else { return }
        if json.isEmpty {
            blocks[index]?["input"] = .object([:])
        } else if let input = try? JSONValue.decode(Data(json.utf8)) {
            blocks[index]?["input"] = input
        }
    }

    private mutating func mergeUsage(_ value: JSONValue?) {
        guard let value else { return }
        if let tokens = value["input_tokens"]?.intValue { usage.inputTokens = tokens }
        if let tokens = value["output_tokens"]?.intValue { usage.outputTokens = tokens }
        if let tokens = value["cache_read_input_tokens"]?.intValue { usage.cacheReadInputTokens = tokens }
        if let tokens = value["cache_creation_input_tokens"]?.intValue { usage.cacheCreationInputTokens = tokens }
    }
}
