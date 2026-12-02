import SwiftData
import SwiftUI

// MARK: - Thread

/// A Coach conversation as a chat: the person's messages right-aligned on `surface`, Coach's
/// replies left-aligned under a Coach label, workout drafts as cards (DESIGN.md §9).
struct CoachThread: View {
    let model: CoachConversationModel
    let unit: WeightUnit
    let onStart: (WorkoutProposal) -> Void
    let onOpen: (WorkoutProposal) -> Void

    var body: some View {
        let (turns, liveText) = CoachTurn.splittingLiveReply(allTurns, pendingMessage: model.pendingMessage)
        LazyVStack(alignment: .leading, spacing: SBSpace.s24) {
            ForEach(Array(turns.enumerated()), id: \.offset) { _, turn in
                switch turn {
                case .person(let text):
                    PersonBubble(text: text)
                case .coach(let text, let proposals):
                    CoachReply(text: text) {
                        ForEach(Array(proposals.enumerated()), id: \.offset) { _, proposal in
                            ProposalCard(proposal: proposal, unit: unit,
                                         primary: (String(localized: "Start"), { onStart(proposal) }),
                                         secondary: (String(localized: "Open draft"), { onOpen(proposal) }))
                        }
                    }
                }
            }
            if let pending = model.pendingMessage, !turns.isPerson(pending) {
                PersonBubble(text: pending)
            }
            if model.status == .working {
                let text = [liveText, model.streamingText].filter { !$0.isEmpty }.joined(separator: "\n\n")
                CoachReply(text: text) {
                    ActivityLine(phase: model.phase, hasText: !text.isEmpty)
                }
            }
            if case .failed(let message, let recovery) = model.status {
                CoachErrorView(message: message, recovery: recovery)
            }
        }
    }

    private var allTurns: [CoachTurn] {
        model.turns(unit: unit)
    }
}

private extension Array where Element == CoachTurn {
    func isPerson(_ text: String) -> Bool {
        if case .person(let last)? = last(where: { if case .person = $0 { true } else { false } }) { return last == text }
        return false
    }
}

private struct PersonBubble: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: SBSpace.s32 + SBSpace.s32)
            Text(text).sbText(.body)
                .padding(.horizontal, SBSpace.s14)
                .padding(.vertical, SBSpace.s12)
                .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "You: \(text)"))
    }
}

private struct CoachReply<Extra: View>: View {
    let text: String
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            SBCoachLabel(String(localized: "Coach"))
            if !text.isEmpty {
                Text(Self.attributed(text)).sbText(.body)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            extra
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Light inline Markdown (bold, italics) if Coach used any; plain text otherwise.
    private static func attributed(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// What Coach is doing while a reply is on its way.
private struct ActivityLine: View {
    let phase: ClaudeAgent.Phase
    let hasText: Bool

    @ScaledMetric(relativeTo: .caption) private var markSize = SBSize.Icon.brandMark

    var body: some View {
        HStack(spacing: SBSpace.s8) {
            SBThinkingMark(size: markSize)
            Text(label).sbText(.meta)
        }
        .accessibilityElement(children: .combine)
    }

    private var label: String {
        switch phase {
        case .usingTools(let names):
            if names.contains(CoachTools.proposeWorkoutName) { return String(localized: "Drafting a workout") }
            if names.contains("recent_history") { return String(localized: "Reading your history") }
            if names.contains("list_exercises") || names.contains("list_equipment") { return String(localized: "Checking your library") }
            return String(localized: "Looking at your training")
        case .responding, .idle:
            return hasText ? String(localized: "Writing") : String(localized: "Thinking")
        }
    }
}

struct CoachErrorView: View {
    let message: String
    let recovery: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SBSpace.s4) {
            Text(message).sbText(.body)
            if let recovery { Text(recovery).sbText(.bodySmall) }
        }
        .padding(SBLayout.cardPaddingCompact)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Draft card

/// A workout draft inside a Coach reply: mark, title, summary, exercises, two actions.
struct ProposalCard: View {
    let proposal: WorkoutProposal
    let unit: WeightUnit
    let primary: (title: String, action: () -> Void)
    let secondary: (title: String, action: () -> Void)

    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: SBSpace.s12) {
                SBTypeMark(kind: proposal.type.mark, size: SBSize.Mark.m)
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(proposal.name).sbText(.itemTitle)
                    Text(ProposalSummary.line(proposal, context: context)).sbText(.meta)
                }
            }
            ProposalExerciseList(proposal: proposal, unit: unit, rowSize: .compact)
                .padding(.top, SBSpace.s14)
            HStack(spacing: SBSpace.s10) {
                Button(secondary.title, action: secondary.action).buttonStyle(.sbSecondary(.compact))
                Button(primary.title, action: primary.action).buttonStyle(.sbPrimary(.compact))
            }
            .padding(.top, SBSpace.s14)
        }
        .padding(SBLayout.cardPaddingCompact)
        .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
        .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Workout draft: \(proposal.name)"))
    }
}

/// Numbered exercises of a draft with each one's scheme.
struct ProposalExerciseList: View {
    let proposal: WorkoutProposal
    let unit: WeightUnit
    var rowSize: SBRowSize = .regular

    @Environment(\.modelContext) private var context
    @State private var entries: [WorkoutExercise] = []

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                SBRow(size: rowSize) {
                    Text(String(format: "%02d", index + 1)).sbText(.meta).frame(width: SBSize.Icon.tall, alignment: .leading)
                    Text(entry.name).sbText(.body)
                } trailing: {
                    Text(entry.targetLabel(unit: unit)).sbText(.value)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .sbRuleAbove()
        .task(id: proposal) { entries = proposal.entries(in: context) }
    }
}

enum ProposalSummary {
    /// "Strength · 5 exercises · 42 min"
    @MainActor
    static func line(_ proposal: WorkoutProposal, context: ModelContext) -> String {
        let defaultRest = CoachTools.profile(in: context)?.defaultRestSeconds ?? 120
        let seconds = proposal.entries(in: context).reduce(0) { $0 + $1.estimatedSeconds(defaultRest: defaultRest) }
        let count = proposal.items.count
        let exercises = count == 1 ? String(localized: "1 exercise") : String(localized: "\(count) exercises")
        return "\(proposal.type.label) · \(exercises) · \(Format.minutes(max(1, seconds / 60)))"
    }
}

// MARK: - Reply bar

/// Text field with dictation and the submit arrow, pinned at the bottom of Coach screens.
struct CoachReplyBar: View {
    let placeholder: String
    @Binding var text: String
    let dictation: Dictation
    let isSending: Bool
    /// Why replying is unavailable. When set, the bar is greyed out and shows this instead of the placeholder.
    var lockedReason: String?
    /// Receives the sent text; the bar has already cleared itself.
    let onSend: (String) -> Void

    /// Bumped on send to replace the text field. Keyboard dictation keeps its own copy of the text
    /// and writes it back after the binding is cleared; a new field leaves it nothing to write to.
    @State private var fieldGeneration = 0

    private var isLocked: Bool { lockedReason != nil }
    private var canSend: Bool { !isLocked && !isSending && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        SBTextField(placeholder: lockedReason ?? placeholder, text: $text) {
            SBDictationButton(style: .glyph, color: SBColor.textMuted, isListening: dictation.isListening) {
                Task { await dictation.toggle(appendingTo: text) }
            }
            .disabled(isLocked)
            SBSubmitButton(label: String(localized: "Send"), isWorking: isSending) { send() }
                .disabled(!canSend)
        }
        .id(fieldGeneration)
        .disabled(isLocked)
        .onSubmit(send)
        .submitLabel(.send)
        .onChange(of: dictation.text) { _, transcript in
            if dictation.isListening { text = transcript }
        }
    }

    private func send() {
        guard canSend else { return }
        let message = text
        Task { await dictation.cancel() }
        text = ""
        fieldGeneration += 1
        onSend(message)
    }
}

// MARK: - Acting on drafts

/// Saving or starting a Coach draft.
enum ProposalActions {
    /// A one-off workout to start now; it stays unsaved until the person saves it.
    static func workoutToStart(_ proposal: WorkoutProposal, context: ModelContext) -> Workout {
        proposal.makeWorkout(in: context, isSaved: false)
    }

    /// Saves the draft as a workout and plans it on `date`.
    static func saveToPlan(_ proposal: WorkoutProposal, on date: Date, context: ModelContext) {
        let workout = proposal.makeWorkout(in: context, isSaved: true)
        context.insert(ScheduledWorkout(workout: workout, date: Calendar.current.startOfDay(for: date)))
        context.saveReportingFailure()
    }
}

/// A draft's full detail with Save to plan and Start, opened from a card in a conversation.
struct ProposalSheet: View {
    let proposal: WorkoutProposal
    let unit: WeightUnit
    let onStart: () -> Void
    let onSave: () -> Void
    let onClose: () -> Void

    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SBSheetHeader(title: proposal.name, eyebrow: String(localized: "Coach draft"),
                          actionTitle: String(localized: "Done"), action: onClose)
            Text(ProposalSummary.line(proposal, context: context)).sbText(.meta).padding(.top, SBSpace.s8)
            ProposalExerciseList(proposal: proposal, unit: unit).padding(.top, SBSpace.s16)
            if let why = proposal.why {
                Text(why).sbText(.bodySmall).padding(.top, SBSpace.s14)
            }
            HStack(spacing: SBSpace.s10) {
                Button(String(localized: "Save to plan"), action: onSave).buttonStyle(.sbSecondary(.compact))
                Button(String(localized: "Start"), action: onStart).buttonStyle(.sbPrimary(.compact))
            }
            .padding(.top, SBSpace.s24)
        }
    }
}
