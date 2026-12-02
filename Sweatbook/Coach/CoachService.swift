import Foundation
import Observation
import SwiftData

/// App-wide access to Coach: the saved API keys, building clients and agents from Settings,
/// and recording token usage. Lives in the environment.
@Observable
final class CoachService {
    /// What is known about the saved key for one provider.
    enum KeyState: Hashable {
        case unknown
        case missing
        /// Saved; the last four characters, for "•••• 7Q2F".
        case saved(lastFour: String)
    }

    /// Result of the Settings "Test connection" action.
    enum ConnectionCheck: Hashable {
        case idle
        case checking
        case succeeded(model: String)
        case failed(String)
    }

    private(set) var keyStates: [CoachProvider: KeyState] = [:]
    private(set) var connectionCheck: ConnectionCheck = .idle

    /// Open conversations, so a screen that starts one and the screen that shows it share it.
    @ObservationIgnored private var conversations: [PersistentIdentifier: CoachConversationModel] = [:]
    @ObservationIgnored private let keyStore: CoachKeyStore
    /// Replaces the network in UI tests and previews.
    @ObservationIgnored private let transport: (any ClaudeTransport)?

    init(keyStore: CoachKeyStore = CoachKeyStore(), transport: (any ClaudeTransport)? = nil) {
        self.keyStore = keyStore
        self.transport = transport
    }

    func keyState(for provider: CoachProvider) -> KeyState {
        keyStates[provider] ?? .unknown
    }

    // MARK: Keys

    func refreshKeys() async {
        for provider in CoachProvider.allCases {
            let key = try? await keyStore.apiKey(for: provider)
            keyStates[provider] = key.map { .saved(lastFour: String($0.suffix(4))) } ?? .missing
        }
    }

    func saveKey(_ key: String, for provider: CoachProvider) async throws {
        try await keyStore.save(key, for: provider)
        connectionCheck = .idle
        await refreshKeys()
    }

    func removeKey(for provider: CoachProvider) async throws {
        try await keyStore.deleteAPIKey(for: provider)
        connectionCheck = .idle
        await refreshKeys()
    }

    // MARK: Clients

    /// A client for the provider in `settings`, using its saved key.
    func makeClient(for settings: CoachSettings) async throws -> ClaudeClient {
        guard let key = try await keyStore.apiKey(for: settings.provider) else { throw ClaudeError.missingAPIKey }
        if let transport {
            return try ClaudeClient(apiKey: key, provider: settings.provider, transport: transport)
        }
        return try ClaudeClient(apiKey: key, provider: settings.provider)
    }

    /// Sends one tiny request so the person can confirm the key and model work.
    func testConnection(with settings: CoachSettings, context: ModelContext) async {
        connectionCheck = .checking
        var options = settings.agentOptions
        options.maxSteps = 1
        do {
            let client = try await makeClient(for: settings)
            let agent = ClaudeAgent(client: client, system: "Reply with the single word OK.", options: options) { [weak self] model, usage in
                self?.recordUsage(usage, model: model, in: context)
            }
            let reply = try await agent.send("Connection check")
            connectionCheck = .succeeded(model: reply.model)
        } catch {
            connectionCheck = .failed(Self.connectionFailureDetail(error, model: options.model))
        }
    }

    /// The full story for a failed check: what went wrong, the server's explanation or the fix,
    /// and the exact model ID sent, since this is where people debug their key and model access.
    private static func connectionFailureDetail(_ error: any Error, model: String) -> String {
        let localized = error as? any LocalizedError
        return [
            localized?.errorDescription ?? error.localizedDescription,
            localized?.recoverySuggestion,
            String(localized: "Model: \(model)"),
        ]
        .compactMap(\.self)
        .joined(separator: "\n")
    }

    // MARK: Conversations

    /// The live model for a stored conversation, created on first use.
    func model(for conversation: CoachConversation, context: ModelContext) -> CoachConversationModel {
        if let existing = conversations[conversation.persistentModelID] { return existing }
        let model = CoachConversationModel(conversation: conversation, context: context, coach: self)
        conversations[conversation.persistentModelID] = model
        return model
    }

    /// Starts a new conversation and sends its first message.
    func startConversation(_ text: String, kind: CoachConversationKind, context: ModelContext) -> CoachConversationModel {
        let model = CoachConversationModel.start(kind: kind, title: CoachPrompt.title(for: text), context: context, coach: self)
        conversations[model.conversation.persistentModelID] = model
        // Unstructured on purpose: the reply keeps streaming while the screen that asked is
        // replaced by the conversation screen.
        Task { await model.send(text) }
        return model
    }

    func forget(_ conversation: CoachConversation) {
        conversations[conversation.persistentModelID] = nil
    }

    /// Hides a conversation from History. It stays stored, and its usage stays in the totals.
    func archive(_ conversation: CoachConversation, in context: ModelContext) {
        conversation.archivedAt = .now
        forget(conversation)
        context.saveReportingFailure()
    }

    /// Brings an archived conversation back into History.
    func unarchive(_ conversation: CoachConversation, in context: ModelContext) {
        conversation.archivedAt = nil
        context.saveReportingFailure()
    }

    /// Removes a conversation for good. Its usage records stay, so the month's totals don't change.
    func delete(_ conversation: CoachConversation, in context: ModelContext) {
        forget(conversation)
        context.delete(conversation)
        context.saveReportingFailure()
    }

    /// Whether Coach is still answering in this conversation; it can't be deleted until it finishes,
    /// because the reply is written back to it.
    func isAnswering(in conversation: CoachConversation) -> Bool {
        conversations[conversation.persistentModelID]?.status == .working
    }

    // MARK: Usage

    func recordUsage(_ usage: ClaudeUsage, model: String, in context: ModelContext) {
        guard usage.totalTokens > 0 else { return }
        context.insert(CoachUsageRecord(model: model, usage: usage))
        context.saveReportingFailure()
    }
}

extension CoachService {
    /// The service for this launch. UI tests get canned replies and their own Keychain items,
    /// so they never touch the network or the person's keys.
    static func forLaunch() -> CoachService {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains(LaunchArgument.uiTestingCoach) {
            // A key in its own test Keychain item, and canned replies that draft a workout.
            let keyStore = CoachKeyStore(service: "Sweatbook.UITests.Coach")
            let service = CoachService(keyStore: keyStore, transport: StubClaudeTransport(proposesWorkout: true))
            Task {
                try? await keyStore.save("ui-test-key", for: .bedrock)
                await service.refreshKeys()
            }
            return service
        }
        if arguments.contains(LaunchArgument.uiTesting) {
            return CoachService(keyStore: CoachKeyStore(service: "Sweatbook.UITests"), transport: StubClaudeTransport())
        }
        #endif
        return CoachService()
    }
}
