import SwiftData
import SwiftUI

/// 13 Coach session — one conversation as a chat, with drafts as cards and a reply bar.
struct CoachSessionScreen: View {
    let conversationID: PersistentIdentifier

    @Environment(\.modelContext) private var context
    @Environment(CoachService.self) private var coach

    var body: some View {
        if let conversation = context.model(for: conversationID) as? CoachConversation {
            CoachSessionView(model: coach.model(for: conversation, context: context))
        }
    }
}

private struct CoachSessionView: View {
    let model: CoachConversationModel

    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @State private var reply = ""
    @State private var dictation = Dictation()
    @State private var opened: OpenedProposal?
    @State private var planning: WorkoutProposal?
    @State private var starting: Workout?
    /// What the proposal sheet's button asked for, run once the sheet is gone so the next sheet or
    /// the start-workout question can present.
    @State private var afterProposal: (() -> Void)?

    private var unit: WeightUnit { profiles.first?.unit ?? .pounds }

    var body: some View {
        SBScreen(scrolls: false) {
            SBHeader(String(localized: "Coach")) { SBBackButton() }
        } content: {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.conversation.title).sbText(.title)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, SBSpace.s16)
                        Text(subtitle).sbText(.meta)
                            .padding(.top, SBSpace.s6)
                            .padding(.bottom, SBSpace.s18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .sbRuleBelow()
                        CoachThread(model: model, unit: unit) { proposal in
                            starting = ProposalActions.workoutToStart(proposal, context: context)
                        } onOpen: { proposal in
                            opened = OpenedProposal(proposal: proposal)
                        }
                        .padding(.top, SBSpace.s20)
                        Color.clear.frame(height: SBSpace.s4).id(Self.bottom)
                    }
                    .padding(.bottom, SBSpace.s24)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .onChange(of: model.streamingText) { proxy.scrollTo(Self.bottom, anchor: .bottom) }
                .onChange(of: model.transcript.count) { proxy.scrollTo(Self.bottom, anchor: .bottom) }
            }
            .safeAreaInset(edge: .bottom) {
                CoachReplyBar(placeholder: String(localized: "Reply to Coach"), text: $reply, dictation: dictation,
                              isSending: model.status == .working,
                              lockedReason: model.isArchived ? String(localized: "Archived. Unarchive to keep chatting.") : nil) { text in
                    Task { await model.send(text) }
                }
                .padding(.top, SBSpace.s10)
                .padding(.bottom, SBLayout.bottomPin)
                .background(SBColor.bg)
            }
        }
        .sbSheet(item: $opened, onDismiss: {
            afterProposal?()
            afterProposal = nil
        }) { opened in
            ProposalSheet(proposal: opened.proposal, unit: unit) {
                afterProposal = { starting = ProposalActions.workoutToStart(opened.proposal, context: context) }
                self.opened = nil
            } onSave: {
                afterProposal = { planning = opened.proposal }
                self.opened = nil
            } onClose: {
                self.opened = nil
            }
        }
        .sbSheet(isPresented: Binding(get: { planning != nil }, set: { if !$0 { planning = nil } })) {
            PlanDateSheet { date in
                if let planning { ProposalActions.saveToPlan(planning, on: date, context: context) }
                planning = nil
            } onCancel: { planning = nil }
        }
        .startsWorkout($starting)
        .sensoryFeedback(trigger: model.status) { _, status in
            if case .failed = status { return .error }
            return nil
        }
    }

    private static let bottom = "bottom"

    private var subtitle: String {
        let date = model.conversation.createdAt
        let day = Calendar.current.isDateInToday(date) ? String(localized: "Today") : date.formatted(.dateTime.day().month(.abbreviated))
        return "\(day) · \(date.formatted(date: .omitted, time: .shortened)) · \(model.conversation.kind.label)"
    }
}

/// A draft opened in a sheet.
private struct OpenedProposal: Identifiable {
    let proposal: WorkoutProposal
    let id = UUID()
}
