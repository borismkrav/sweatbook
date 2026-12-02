import SwiftData
import SwiftUI

/// 12 Coach — ask anything, see this month's token use, and pick up earlier conversations.
///
/// The screen is one `List` so History rows get the system swipe and long-press actions;
/// rows are restyled with tokens to keep the grouped-section look.
struct CoachScreen: View {
    let now: Date

    @Environment(\.navigate) private var navigate
    @Environment(\.modelContext) private var context
    @Environment(CoachService.self) private var coach
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(filter: #Predicate<CoachConversation> { $0.archivedAt == nil },
           sort: \CoachConversation.updatedAt, order: .reverse)
    private var conversations: [CoachConversation]
    @Query(filter: #Predicate<CoachConversation> { $0.archivedAt != nil },
           sort: \CoachConversation.archivedAt, order: .reverse)
    private var archived: [CoachConversation]
    @Query private var monthUsage: [CoachUsageRecord]
    @Query private var profiles: [UserProfile]

    @State private var question = ""
    @State private var dictation = Dictation()
    @State private var showsArchived = false
    @State private var closedGroups: Set<HistoryGroup> = []
    @State private var showsKeySheet = false
    @FocusState private var isAskFocused: Bool
    /// Bumped on ask to replace the text field, so keyboard dictation can't write the sent text back.
    @State private var askFieldGeneration = 0

    init(now: Date = .now) {
        self.now = now
        let monthStart = Calendar.current.dateInterval(of: .month, for: now)?.start ?? now
        _monthUsage = Query(filter: #Predicate<CoachUsageRecord> { $0.date >= monthStart })
    }

    var body: some View {
        SBScreen(scrolls: false) {
            HStack(spacing: SBSpace.s10) {
                SBIconView(.coach, variant: .mark, size: SBSize.Icon.m, color: SBColor.accent)
                Text("Coach").sbText(.wordmark)
                Spacer()
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        } content: {
            List {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Ask Coach").sbText(.display)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, SBSpace.s24)
                    Text("Uses your history · my gym · your library").sbText(.meta)
                        .padding(.top, SBSpace.s8)
                    askBox.padding(.top, SBSpace.s24)
                    keyNotice
                    usagePanel.padding(.top, SBSpace.s32)
                }
                .coachListRow()
                history
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .environment(\.defaultMinListRowHeight, 0)
        }
        .task { await coach.refreshKeys() }
        .sbSheet(isPresented: $showsKeySheet) {
            APIKeySheet(provider: provider) { showsKeySheet = false }
        }
        .onChange(of: dictation.text) { _, text in
            if dictation.isListening { question = text }
        }
    }

    // MARK: Ask

    private var askBox: some View {
        VStack(alignment: .leading, spacing: SBSpace.s10) {
            ZStack(alignment: .bottom) {
                TextField("", text: $question,
                          prompt: Text("Build a workout, plan a week, or ask about your training…").foregroundStyle(SBColor.textMuted),
                          axis: .vertical)
                    .sbText(.body)
                    .tint(SBColor.accent)
                    .lineLimit(3...6)
                    .padding(SBSpace.s14)
                    .padding(.bottom, SBSize.touchTarget)
                    .frame(maxWidth: .infinity, minHeight: SBSize.Control.textArea, alignment: .topLeading)
                    .accessibilityLabel(String(localized: "Ask Coach"))
                    .focused($isAskFocused)
                    .id(askFieldGeneration)
                HStack(spacing: 0) {
                    Spacer()
                    SBDictationButton(isListening: dictation.isListening) {
                        Task { await dictation.toggle(appendingTo: question) }
                    }
                    SBSubmitButton(label: String(localized: "Ask")) { ask(question) }
                        .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(SBSpace.s4)
            }
            .background(SBColor.surface, in: RoundedRectangle(cornerRadius: SBRadius.box))
            .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }

            DictationUnavailableNote(state: dictation.state)
        }
    }

    private func ask(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task { await dictation.cancel() }
        // Put the keyboard away so it doesn't come back over History on return.
        isAskFocused = false
        let model = coach.startConversation(trimmed, kind: Self.kind(for: trimmed), context: context)
        question = ""
        askFieldGeneration += 1
        navigate(.coachSession(model.conversation.persistentModelID))
    }

    /// A first guess at what kind of conversation this is; a draft later makes it a workout.
    static func kind(for text: String) -> CoachConversationKind {
        let lowered = text.lowercased()
        if lowered.contains("plan") || lowered.contains("week") || lowered.contains("program") { return .plan }
        if lowered.contains("workout") || lowered.contains("build") || lowered.contains("session") { return .workout }
        return .question
    }

    private var provider: CoachProvider { profiles.first?.coachSettings.provider ?? .bedrock }
    private var calendar: Calendar { UserProfile.calendar(for: profiles.first) }

    /// Adds the key in place, so a missing key is one tap from fixed rather than a trip to Settings.
    @ViewBuilder private var keyNotice: some View {
        if coach.keyState(for: provider) == .missing {
            VStack(alignment: .leading, spacing: 0) {
                Text("Coach needs an API key to answer.").sbText(.bodySmall)
                Button(String(localized: "Add API key")) { showsKeySheet = true }
                    .buttonStyle(.sbText)
            }
            .padding(.top, SBSpace.s12)
        }
    }

    // MARK: Usage

    private var usagePanel: some View {
        let records = monthUsage
        let input = records.reduce(0) { $0 + $1.inputTokens + $1.cacheReadTokens + $1.cacheWriteTokens }
        let output = records.reduce(0) { $0 + $1.outputTokens }
        let cost = records.reduce(0) { $0 + CoachPricing.dollars(for: $1) }
        let start = Calendar.current.dateInterval(of: .month, for: now)?.start ?? now
        return SBSection(title: String(localized: "Usage"),
                         detail: (start..<now).formatted(.interval.month(.abbreviated).day()),
                         insetsRows: false) {
            HStack(spacing: 0) {
                usageCell(String(localized: "Input"), value: input.formatted(.number.notation(.compactName)))
                usageCell(String(localized: "Output"), value: output.formatted(.number.notation(.compactName)))
                    .overlay(alignment: .leading) { Rectangle().fill(SBColor.line).frame(width: SBStroke.hairline) }
                usageCell(String(localized: "Cost"), value: cost.formatted(.currency(code: "USD")), accent: true)
                    .overlay(alignment: .leading) { Rectangle().fill(SBColor.line).frame(width: SBStroke.hairline) }
            }
        } footer: {
            Text("Tokens · month to date · estimated").sbText(.meta)
        }
    }

    private func usageCell(_ label: String, value: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: SBSpace.s8) {
            Text(label).sbText(.meta)
            Text(value).sbText(.number, color: accent ? SBColor.accent : SBColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SBLayout.groupPadding)
        .padding(.vertical, SBSpace.s14)
        .accessibilityElement(children: .combine)
    }

    // MARK: History

    @ViewBuilder private var history: some View {
        let visible = visibleConversations
        HStack(alignment: .firstTextBaseline) {
            Text("History").sbText(.title).accessibilityAddTraits(.isHeader)
            Spacer()
            Text(visible.count == 1 ? String(localized: "1 session") : String(localized: "\(visible.count) sessions"))
                .sbText(.meta)
        }
        .padding(.top, SBSpace.s32)
        .padding(.bottom, SBLayout.sectionGap)
        .coachListRow()

        archivedToggle

        if visible.isEmpty {
            SBSection {
                EmptyStateView(label: archived.isEmpty ? String(localized: "No conversations yet") : String(localized: "No active conversations"),
                               message: String(localized: "Ask Coach for a workout, a plan, or how your training is going."))
                    .padding(.vertical, SBSpace.s16)
            }
            .padding(.bottom, SBLayout.sectionGap)
            .coachListRow()
        } else {
            ForEach(groups(of: visible), id: \.group) { group, items in
                SBFolderHeader(name: group.label, count: items.count, isFolder: false,
                               isOpen: isOpen(group))
                    .coachListRow()
                if !closedGroups.contains(group) {
                    ForEach(items) { conversation in
                        row(conversation, isFirst: conversation.id == items.first?.id,
                            isLast: conversation.id == items.last?.id)
                    }
                }
                Color.clear.frame(height: SBLayout.sectionGap)
                    .accessibilityHidden(true)
                    .coachListRow()
            }
        }
    }

    /// Archived chats stay out of History until the person asks to see them; then they sit
    /// among the active ones by date.
    @ViewBuilder private var archivedToggle: some View {
        if !archived.isEmpty {
            SBSection {
                Toggle(isOn: $showsArchived.animation()) {
                    Text("Show archived").sbText(.bodyLarge, color: SBColor.textMuted)
                }
                .toggleStyle(.sb)
                .frame(minHeight: SBSize.Control.row)
                .accessibilityValue(archived.count == 1 ? String(localized: "1 conversation")
                                                        : String(localized: "\(archived.count) conversations"))
            }
            .padding(.bottom, SBLayout.sectionGap)
            .coachListRow()
        }
    }

    private var visibleConversations: [CoachConversation] {
        showsArchived ? (conversations + archived).sorted { $0.updatedAt > $1.updatedAt } : conversations
    }

    /// A History group's open state, animated so its rows slide in and out like a list section
    /// (and just appear under Reduce Motion).
    private func isOpen(_ group: HistoryGroup) -> Binding<Bool> {
        Binding(get: { !closedGroups.contains(group) },
                set: { open in
                    withAnimation(reduceMotion ? nil : SBMotion.standard) {
                        if open { closedGroups.remove(group) } else { closedGroups.insert(group) }
                    }
                })
    }

    private func groups(of conversations: [CoachConversation]) -> [(group: HistoryGroup, items: [CoachConversation])] {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let today = conversations.filter { calendar.isDate($0.updatedAt, inSameDayAs: now) }
        let week = conversations.filter { !calendar.isDate($0.updatedAt, inSameDayAs: now) && $0.updatedAt >= weekStart }
        let earlier = conversations.filter { $0.updatedAt < weekStart }
        return [(HistoryGroup.today, today), (.thisWeek, week), (.earlier, earlier)]
            .filter { !$0.items.isEmpty }
    }

    /// One History row on the group's `surface`, rounded at the group's ends with a hairline
    /// between rows, as `SBSection` draws it. Swipe left or long-press to archive, or to
    /// unarchive an archived row.
    private func row(_ conversation: CoachConversation, isFirst: Bool, isLast: Bool) -> some View {
        Button { navigate(.coachSession(conversation.persistentModelID)) } label: {
            HStack(spacing: SBSpace.s14) {
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(conversation.title).sbText(.itemTitle).lineLimit(1)
                    Text(meta(conversation)).sbText(.meta)
                }
                Spacer(minLength: 0)
                Text(when(conversation.updatedAt)).sbText(.meta)
                SBIconView(.chevronRight, color: SBColor.textMuted)
            }
            .frame(minHeight: SBSize.Control.rowXLarge)
            .padding(.horizontal, SBLayout.groupPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "Opens the conversation"))
        .overlay(alignment: .bottom) {
            if !isLast { SBDivider().padding(.leading, SBLayout.groupPadding) }
        }
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(
            UnevenRoundedRectangle(topLeadingRadius: isFirst ? SBRadius.box : 0,
                                   bottomLeadingRadius: isLast ? SBRadius.box : 0,
                                   bottomTrailingRadius: isLast ? SBRadius.box : 0,
                                   topTrailingRadius: isFirst ? SBRadius.box : 0)
                .fill(SBColor.surface)
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            rowActions(conversation)
        }
        .contextMenu { rowActions(conversation) }
        .accessibilityActions { rowActions(conversation) }
    }

    /// An empty chat (no message ever got an answer, e.g. there was no API key) has nothing to keep,
    /// so it offers Delete without confirmation instead of Archive.
    static func isEmpty(_ conversation: CoachConversation) -> Bool {
        conversation.messageCount == 0
    }

    /// One set of actions for swipe, long-press and VoiceOver. Chats with messages can only be
    /// archived, never deleted.
    @ViewBuilder private func rowActions(_ conversation: CoachConversation) -> some View {
        if conversation.archivedAt != nil {
            Button(String(localized: "Unarchive"), systemImage: "tray.and.arrow.up") { unarchive(conversation) }
                .tint(SBColor.accent)
        } else if !Self.isEmpty(conversation) {
            Button(String(localized: "Archive"), systemImage: "archivebox") { archive(conversation) }
                .tint(SBColor.accent)
        } else if !coach.isAnswering(in: conversation) {
            Button(String(localized: "Delete"), systemImage: "trash", role: .destructive) { delete(conversation) }
        }
    }

    private func archive(_ conversation: CoachConversation) {
        withAnimation { coach.archive(conversation, in: context) }
    }

    private func unarchive(_ conversation: CoachConversation) {
        withAnimation { coach.unarchive(conversation, in: context) }
    }

    private func delete(_ conversation: CoachConversation) {
        withAnimation { coach.delete(conversation, in: context) }
    }

    private func meta(_ conversation: CoachConversation) -> String {
        let count = conversation.messageCount
        let messages = count == 1 ? String(localized: "1 message") : String(localized: "\(count) messages")
        let summary = "\(conversation.kind.label) · \(messages)"
        return conversation.archivedAt == nil ? summary : "\(summary) · \(String(localized: "Archived"))"
    }

    private func when(_ date: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return date.formatted(date: .omitted, time: .shortened) }
        if let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start, date >= weekStart {
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.day(.twoDigits).month(.abbreviated))
    }
}

// MARK: - History groups

/// The date buckets History is split into; each one collapses on its own.
private enum HistoryGroup: Hashable {
    case today, thisWeek, earlier

    var label: String {
        switch self {
        case .today: String(localized: "Today")
        case .thisWeek: String(localized: "This week")
        case .earlier: String(localized: "Earlier")
        }
    }
}

// MARK: - List rows

private extension View {
    /// A plain List row that draws only its content: no insets, separator or cell background.
    func coachListRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

#if DEBUG
#Preview("Coach") {
    NavigationStack { CoachScreen() }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .preferredColorScheme(.dark)
}

#Preview("Coach · history") {
    let container = SampleData.previewContainer()
    let context = container.mainContext
    for (title, kind, hoursAgo) in [("Push day with dumbbells", CoachConversationKind.workout, 1.0),
                                    ("Plan my next four weeks", .plan, 30), ("Why is my squat stalling?", .question, 200)] {
        let conversation = CoachConversation(title: title, kind: kind, systemPrompt: "", createdAt: .now.addingTimeInterval(-hoursAgo * 3600))
        conversation.messageCount = 4
        context.insert(conversation)
    }
    let archived = CoachConversation(title: "Archived chat", kind: .question, systemPrompt: "")
    archived.archivedAt = .now
    context.insert(archived)
    context.insert(CoachUsageRecord(model: "claude-sonnet-5-5",
                                    usage: ClaudeUsage(inputTokens: 4_200, outputTokens: 1_800, cacheReadInputTokens: 52_000)))
    return NavigationStack { CoachScreen() }
        .modelContainer(container)
        .environment(CoachService())
        .preferredColorScheme(.dark)
}

#Preview("Coach · largest text") {
    NavigationStack { CoachScreen() }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
#endif
