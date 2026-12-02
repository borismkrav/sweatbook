#if DEBUG
import Foundation

/// Canned Claude replies for UI tests and previews, in the real stream format. With
/// `proposesWorkout`, the first reply drafts a workout through `propose_workout` and the reply
/// after the tool result is short text; otherwise every reply is text.
nonisolated struct StubClaudeTransport: ClaudeTransport {
    var proposesWorkout = false

    func send(_ request: URLRequest) async throws -> ClaudeHTTPResponse {
        let body = request.httpBody.flatMap { try? JSONValue.decode($0) }
        let lastMessage = body?["messages"]?.arrayValue?.last
        let answeringTool = lastMessage?["content"]?.arrayValue?.contains { $0["type"]?.stringValue == "tool_result" } ?? false
        let events = proposesWorkout && !answeringTool ? Self.proposal : Self.text(
            proposesWorkout ? "Here it is: squats first while you’re fresh." : "Here’s a lighter session: keep the squats, swap lunges for step-ups."
        )
        let encoder = JSONValue.makeEncoder()
        let lines = events.map { "data: " + String(decoding: (try? encoder.encode($0)) ?? Data(), as: UTF8.self) }
        return ClaudeHTTPResponse(statusCode: 200, headers: [:], lines: AsyncThrowingStream { continuation in
            lines.forEach { continuation.yield($0) }
            continuation.finish()
        })
    }

    private static func text(_ reply: String) -> [JSONValue] {
        [
            ["type": "message_start", "message": ["id": "msg_stub", "model": "stub", "usage": ["input_tokens": 10, "output_tokens": 1]]],
            ["type": "content_block_start", "index": 0, "content_block": ["type": "text", "text": ""]],
            ["type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": .string(reply)]],
            ["type": "content_block_stop", "index": 0],
            ["type": "message_delta", "delta": ["stop_reason": "end_turn"], "usage": ["output_tokens": 20]],
            ["type": "message_stop"],
        ]
    }

    private static let proposal: [JSONValue] = {
        let input: JSONValue = [
            "name": "Quick legs", "type": "strength", "why": "Squats first, then machine work.",
            "exercises": [
                ["exercise_key": "back-squat", "sets": 3, "reps": 5, "weight": 185],
                ["exercise_key": "leg-press", "sets": 3, "reps": 10, "weight": 270],
            ],
        ]
        let json = String(decoding: (try? JSONValue.makeEncoder().encode(input)) ?? Data(), as: UTF8.self)
        return [
            ["type": "message_start", "message": ["id": "msg_stub_tool", "model": "stub", "usage": ["input_tokens": 10, "output_tokens": 1]]],
            ["type": "content_block_start", "index": 0,
             "content_block": ["type": "tool_use", "id": "toolu_stub", "name": .string(CoachTools.proposeWorkoutName), "input": [:]]],
            ["type": "content_block_delta", "index": 0, "delta": ["type": "input_json_delta", "partial_json": .string(json)]],
            ["type": "content_block_stop", "index": 0],
            ["type": "message_delta", "delta": ["stop_reason": "tool_use"], "usage": ["output_tokens": 40]],
            ["type": "message_stop"],
        ]
    }()
}
#endif
