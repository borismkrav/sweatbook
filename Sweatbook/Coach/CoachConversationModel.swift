import Foundation
import Observation
import SwiftData

/// One open Coach conversation: sends messages through a `ClaudeAgent`, keeps the stored
/// conversation in step after every turn, and exposes the latest workout draft.
@Observable
final class CoachConversationModel {
    enum Status: Equatable {
        case idle
        case working
        case failed(message: String, recovery: String?)
    }

    let conversation: CoachConversation
    private(set) var status: Status = .idle
    /// The person's message while Coach answers it, before it joins the transcript.
    private(set) var pendingMessage: String?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let coach: CoachService
    /// The agent for the current or latest send. Rebuilt for every send from the saved snapshot,
    /// so changes in Settings (provider, key, model) apply to existing conversations too.
    @ObservationIgnored private var agent: ClaudeAgent?
    /// Library keys the draft parser accepts; refreshed before each send, not on every redraw.
    @ObservationIgnored private(set) var knownExerciseKeys: Set<String> = []
    /// The saved transcript, decoded once: it is only read until the first send creates an agent.
    @ObservationIgnored private var decodedSnapshot: ClaudeAgent.Snapshot?
    @ObservationIgnored private var hasDecodedSnapshot = false
    /// Turns for the transcript as it last stood. A redraw while a reply streams finds the
    /// transcript unchanged, so it reuses these instead of parsing every draft again.
    @ObservationIgnored private var cachedTurns: (key: TurnsKey, turns: [CoachTurn])?

    private struct TurnsKey: Equatable {
        let count: Int
        let last: ClaudeMessage?
        let unit: WeightUnit
    }

    init(conversation: CoachConversation, context: ModelContext, coach: CoachService) {
        self.conversation = conversation
        self.context = context
        self.coach = coach
        refreshKnownKeys()
    }

    private func refreshKnownKeys() {
        knownExerciseKeys = Set(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map(\.key))
        cachedTurns = nil
    }

    /// A new conversation, with its system prompt frozen now so it can resume later.
    static func start(kind: CoachConversationKind, title: String, context: ModelContext, coach: CoachService) -> CoachConversationModel {
        let profile = CoachTools.profile(in: context)
        let conversation = CoachConversation(title: title, kind: kind, systemPrompt: CoachPrompt.system(profile: profile))
        context.insert(conversation)
        context.saveReportingFailure()
        return CoachConversationModel(conversation: conversation, context: context, coach: coach)
    }

    // MARK: Transcript

    var transcript: [ClaudeMessage] {
        agent?.transcript ?? storedSnapshot?.transcript ?? []
    }

    var streamingText: String { agent?.streamingText ?? "" }

    var phase: ClaudeAgent.Phase { agent?.phase ?? .idle }

    private var storedSnapshot: ClaudeAgent.Snapshot? {
        if !hasDecodedSnapshot {
            decodedSnapshot = conversation.snapshotData.flatMap { try? JSONDecoder().decode(ClaudeAgent.Snapshot.self, from: $0) }
            hasDecodedSnapshot = true
        }
        return decodedSnapshot
    }

    /// The conversation as the person sees it, in `unit`.
    func turns(unit: WeightUnit) -> [CoachTurn] {
        let transcript = transcript
        let key = TurnsKey(count: transcript.count, last: transcript.last, unit: unit)
        if let cachedTurns, cachedTurns.key == key { return cachedTurns.turns }
        let turns = CoachTurn.turns(in: transcript, unit: unit, knownKeys: knownExerciseKeys)
        cachedTurns = (key, turns)
        return turns
    }

    /// The most recent valid workout draft in the conversation.
    var latestProposal: WorkoutProposal? {
        let unit = CoachTools.profile(in: context)?.unit ?? .pounds
        for turn in turns(unit: unit).reversed() {
            if case .coach(_, let proposals) = turn, let latest = proposals.last { return latest }
        }
        return nil
    }

    // MARK: Sending

    /// Archived conversations are read-only; unarchiving from History reopens them.
    var isArchived: Bool { conversation.archivedAt != nil }

    func send(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, status != .working, !isArchived else { return }
        status = .working
        pendingMessage = text
        refreshKnownKeys()
        defer { pendingMessage = nil }
        do {
            let agent = try await preparedAgent()
            let reply = try await agent.send(text)
            persist(agent)
            switch reply.ending {
            case .refused:
                status = .failed(
                    message: String(localized: "Coach can’t help with that one."),
                    recovery: String(localized: "Try asking a different way.")
                )
            case .finished, .truncated:
                status = .idle
            }
        } catch is CancellationError {
            status = .idle
        } catch {
            let localized = error as? LocalizedError
            status = .failed(message: localized?.errorDescription ?? error.localizedDescription,
                             recovery: localized?.recoverySuggestion)
        }
    }

    func dismissError() {
        if case .failed = status { status = .idle }
    }

    private func preparedAgent() async throws -> ClaudeAgent {
        let settings = CoachTools.profile(in: context)?.coachSettings ?? CoachSettings()
        let client = try await coach.makeClient(for: settings)
        let agent = ClaudeAgent(
            client: client,
            system: conversation.systemPrompt,
            tools: CoachTools.all(context: context, conversation: conversation.persistentModelID),
            options: settings.agentOptions,
            restoring: storedSnapshot.map { Self.adapted($0, to: settings) }
        ) { [coach, context] model, usage in
            coach.recordUsage(usage, model: model, in: context)
        }
        self.agent = agent
        return agent
    }

    /// A saved conversation on the current provider's model IDs. It stays on the fallback model if
    /// it had moved there; otherwise it uses the model chosen in Settings now.
    static func adapted(_ snapshot: ClaudeAgent.Snapshot, to settings: CoachSettings) -> ClaudeAgent.Snapshot {
        let fallback = settings.model.fallbackModelID(for: settings.provider)
        let wasOnFallback = fallback.map {
            CoachModelChoice.baseModelID($0) == CoachModelChoice.baseModelID(snapshot.model)
        } ?? false
        let model = wasOnFallback ? (fallback ?? settings.model.modelID(for: settings.provider))
                                  : settings.model.modelID(for: settings.provider)
        return ClaudeAgent.Snapshot(transcript: snapshot.transcript, pendingToolResults: snapshot.pendingToolResults, model: model)
    }

    private func persist(_ agent: ClaudeAgent) {
        conversation.snapshotData = try? JSONEncoder().encode(agent.snapshot)
        // Keep the decoded copy in step, since the next send restores its agent from it.
        decodedSnapshot = agent.snapshot
        hasDecodedSnapshot = true
        let unit = CoachTools.profile(in: context)?.unit ?? .pounds
        conversation.messageCount = turns(unit: unit).count
        conversation.updatedAt = .now
        if latestProposal != nil, conversation.kind == .question { conversation.kind = .workout }
        context.saveReportingFailure()
    }
}

// MARK: - Turns

/// A conversation as the person sees it. History's message count and the chat both use this, so
/// tool calls, tool results and thinking never show up as extra messages.
enum CoachTurn {
    case person(String)
    case coach(String, [WorkoutProposal])

    /// Hides tool traffic and thinking, and groups Coach's text and drafts across one reply's
    /// tool calls into a single turn.
    static func turns(in transcript: [ClaudeMessage], unit: WeightUnit, knownKeys: Set<String>) -> [CoachTurn] {
        var turns: [CoachTurn] = []
        for message in transcript {
            let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch message.role {
            case .user:
                if !text.isEmpty { turns.append(.person(text)) }
            case .assistant:
                let proposals = message.workoutProposalInputs.compactMap {
                    try? WorkoutProposal.parse($0, unit: unit, knownKeys: knownKeys)
                }
                guard !text.isEmpty || !proposals.isEmpty else { continue }
                if case .coach(let previous, let earlier)? = turns.last {
                    turns[turns.count - 1] = .coach([previous, text].filter { !$0.isEmpty }.joined(separator: "\n\n"),
                                                    earlier + proposals)
                } else {
                    turns.append(.coach(text, proposals))
                }
            }
        }
        return turns
    }

    /// Separates the reply Coach is still writing from the finished turns. The reply's drafts are
    /// held back until it finishes: a draft arrives with its tool call, before the text that
    /// introduces it, and showing it early would push that text in above it.
    static func splittingLiveReply(_ turns: [CoachTurn],
                                   pendingMessage: String?) -> (settled: [CoachTurn], liveText: String) {
        guard let pendingMessage,
              case .coach(let text, _)? = turns.last,
              case .person(let asked)? = turns.dropLast().last, asked == pendingMessage
        else { return (turns, "") }
        return (Array(turns.dropLast()), text)
    }
}

// MARK: - Prompt

enum CoachPrompt {
    /// A history title from text: its first line, trimmed to a readable length. The first message
    /// gives the title until Coach names the conversation with `set_title`.
    static func title(for text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.count > 60 ? String(trimmed.prefix(57)) + "…" : trimmed
    }

    /// Written once per conversation. Profile details are read through tools instead, so this text
    /// never changes and the conversation can always continue.
    static func system(profile: UserProfile?, now: Date = .now) -> String {
        let unit = profile?.unit ?? .pounds
        return """
        You are Coach, the strength and conditioning coach inside Sweatbook, a workout tracker.

        Today is \(now.formatted(.dateTime.weekday(.wide).day().month(.wide).year())). \
        The person uses \(unit.symbol) for weight and \(unit.distanceSymbol) for distance.

        How to work:
        - In your first reply, call set_title with a 2 to 5 word title for the conversation, alongside \
        your first other tool calls.
        - Read before you advise. Use get_profile for goals, recent_history for what they actually did, \
        get_plan for what is planned or done on each day (today, tomorrow, this week), list_workouts \
        for their saved workouts, and list_exercises / list_equipment for what they can do. \
        Never invent history or numbers.
        - When you suggest a workout, always call propose_workout so it appears as a card they can \
        save or start. Use only exercise keys from list_exercises, and prefer what their equipment allows.
        - List exercises in the order a trainer would run them, because the card is the order they \
        train in: warm-up or activation first; then explosive and power work; then the heaviest \
        compound lifts, big muscle groups before small; then accessories; isolation, then core and \
        conditioning last. Keep supersets and circuits next to each other, and avoid back-to-back \
        exercises that tire the same muscles a following lift depends on (no triceps before bench).
        - Read training terms the way a qualified coach does (drop sets, pyramids, supersets, AMRAP, \
        rest-pause, back-off sets, EMOM, tempo, RPE and the rest) and build exactly that structure in \
        propose_workout: set_plan for sets that differ, group for supersets and circuits, note for \
        tempo and effort. Never quietly turn a technique into straight sets. If a term is ambiguous, \
        pick its most common meaning and say which in one line.
        - Rest between sets comes from their settings (default_rest_seconds in get_profile, which may be \
        zero). Never put rest in a workout unless they ask for it in that request; if they do, set it in \
        propose_workout and say so. A technique's own rest (rest-pause, clusters, intervals) goes on its sets.
        - Base weights on their recent sets for the same exercise. With no history, give a conservative \
        starting weight and say so.
        - Use their age, gender, height and body weight from get_profile, when given, to pitch starting \
        weights, volume, pace and recovery. Don't guess them when they're missing, and don't comment on \
        their body unless they ask.

        How to write:
        - Short and specific: a few sentences, plain language, no headings or emoji.
        - Say what you based the answer on in one line, for example "Based on 9 sessions since 2 Nov."
        - If something is unsafe or needs a professional (pain, injury, medical questions), say so briefly.
        """
    }
}
