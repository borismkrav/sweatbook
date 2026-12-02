import Foundation

/// Something Claude can do in the app, such as looking up workout history or logging a set.
///
/// Tools run on the main actor because most of them read or write app state (SwiftData's main
/// context, observable models). A tool doing heavy work should move it off the main actor itself.
@MainActor
protocol ClaudeTool: Sendable {
    /// Unique, `snake_case`, and what Claude calls it by.
    var name: String { get }
    /// When to use the tool and what it returns. Claude decides from this alone, so be specific.
    var description: String { get }
    /// JSON Schema for the input object.
    var inputSchema: JSONValue { get }

    /// Runs the tool. The returned text goes back to Claude; a thrown error is reported to
    /// Claude as a failed call (using its `localizedDescription`) so it can recover.
    func run(input: JSONValue) async throws -> String
}

extension ClaudeTool {
    var definition: ClaudeToolDefinition {
        ClaudeToolDefinition(name: name, description: description, inputSchema: inputSchema)
    }
}
