import SwiftData
import SwiftUI

/// 05 Settings — profile, library, preferences, Coach configuration and data export.
struct SettingsScreen: View {
    @Environment(\.navigate) private var navigate
    @Environment(CoachService.self) private var coach
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }) private var exercises: [Exercise]
    @Query(filter: #Predicate<Workout> { $0.isSaved && !$0.isArchived }) private var workouts: [Workout]
    @Query private var equipment: [Equipment]

    @State private var sheet: SettingsSheet?

    var body: some View {
        SBScreen {
            SBHeader(String(localized: "Settings"))
        } content: {
            if let profile = profiles.first {
                SettingsContent(
                    profile: profile,
                    counts: (exercises.count, workouts.count, equipment.count),
                    sheet: $sheet
                )
            }
        }
        .sbSheet(item: $sheet) { sheet in
            if let profile = profiles.first {
                SettingsSheetContent(sheet: sheet, profile: profile) { self.sheet = nil }
            }
        }
        .task { await coach.refreshKeys() }
    }
}

/// Which bottom sheet Settings is showing.
enum SettingsSheet: String, Identifiable {
    case rest, weekStart, provider, apiKey, model, maxTokens
    var id: Self { self }
}

// MARK: - Content

private struct SettingsContent: View {
    @Bindable var profile: UserProfile
    let counts: (exercises: Int, workouts: Int, equipment: Int)
    @Binding var sheet: SettingsSheet?

    @Environment(\.navigate) private var navigate
    @Environment(CoachService.self) private var coach
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: SBLayout.sectionGapLarge) {
            SBSection { profileRow }
            library
            preferences
            coachSection
            data
        }
        .padding(.top, SBSpace.s16)
    }

    // MARK: Profile

    private var profileRow: some View {
        Button { navigate(.profile) } label: {
            HStack(spacing: SBSpace.s16) {
                ProfileAvatar(name: profile.name, photoData: profile.photoData, size: SBSize.Circle.avatarRow)
                VStack(alignment: .leading, spacing: SBSpace.s4) {
                    Text(profile.name.isEmpty ? String(localized: "Add your name") : profile.name)
                        .sbText(.title, color: profile.name.isEmpty ? SBColor.textMuted : SBColor.text)
                    Text(profile.profileSummary).sbText(.meta)
                }
                Spacer(minLength: 0)
                SBIconView(.chevronRight, color: SBColor.textMuted)
            }
            .frame(minHeight: SBSize.Circle.avatarRow)
            .padding(.vertical, SBSpace.s14)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .accessibilityLabel(profile.name.isEmpty
            ? String(localized: "Edit profile")
            : String(localized: "Edit profile: \(profile.name)"))
    }

    // MARK: Library

    private var library: some View {
        SBSection(title: String(localized: "Library")) {
            SBDisclosureRow(String(localized: "Exercises"), icon: .exercises, summary: "\(counts.exercises)") {
                navigate(.exerciseLibrary)
            }
            SBDisclosureRow(String(localized: "Workouts"), icon: .workouts, summary: "\(counts.workouts)") {
                navigate(.workouts)
            }
            SBDisclosureRow(String(localized: "Equipment"), icon: .equipment, summary: "\(counts.equipment)") {
                navigate(.equipment)
            }
        }
    }

    // MARK: Preferences

    private var preferences: some View {
        SBSection(title: String(localized: "Preferences")) {
            SBRow {
                Text("Units").sbText(.bodyLarge)
            } trailing: {
                SBSegmented(
                    options: [(WeightUnit.pounds, "LB"), (.kilograms, "KG")],
                    selection: $profile.unit,
                    fillsWidth: false
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel(String(localized: "Units"))
            }
            SBDisclosureRow(String(localized: "Default rest"), summary: Format.rest(seconds: profile.defaultRestSeconds).uppercased(),
                            summaryIsValue: true, opensSheet: true) { sheet = .rest }
            SBDisclosureRow(String(localized: "Week starts"), summary: weekStartName.uppercased(), summaryIsValue: true,
                            opensSheet: true) { sheet = .weekStart }
        }
    }

    private var weekStartName: String {
        Calendar.current.standaloneWeekdaySymbols[profile.firstWeekday - 1]
    }

    // MARK: Coach

    private var settings: CoachSettings { profile.coachSettings }

    private var coachSection: some View {
        SBSection(title: String(localized: "Coach"), icon: .coach) {
            SBDisclosureRow(String(localized: "Provider"), summary: settings.provider == .bedrock ? "BEDROCK" : "ANTHROPIC",
                            summaryIsValue: true, opensSheet: true) { sheet = .provider }
            apiKeyRow
            SBDisclosureRow(String(localized: "Model"), summary: settings.model.shortLabel.uppercased(), summaryIsValue: true,
                            opensSheet: true) { sheet = .model }
            SBRow {
                Text("Effort").sbText(.bodyLarge)
            } trailing: {
                SBSegmented(
                    options: CoachSettings.effortOptions.map { ($0, $0.rawValue.uppercased()) },
                    selection: Binding(
                        get: { settings.effort },
                        set: { profile.coachEffortRaw = $0.rawValue }
                    ),
                    fillsWidth: false
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel(String(localized: "Effort"))
            }
            SBDisclosureRow(String(localized: "Max output tokens"), summary: profile.coachMaxTokens.formatted(),
                            summaryIsValue: true, opensSheet: true) { sheet = .maxTokens }
            connectionRow
        } footer: {
            Text("Applies to every Coach request. Higher effort and more tokens give deeper answers but take longer.")
                .sbText(.bodySmall)
        }
    }

    @ViewBuilder private var apiKeyRow: some View {
        switch coach.keyState(for: settings.provider) {
        case .saved(let lastFour):
            SBDisclosureRow(String(localized: "API key"), summary: "•••• \(lastFour)", summaryIsValue: true,
                            opensSheet: true) { sheet = .apiKey }
                .accessibilityValue(String(localized: "Saved, ending in \(lastFour)"))
        case .missing, .unknown:
            SBDisclosureRow(String(localized: "API key"), summary: String(localized: "Not set"), opensSheet: true) {
                sheet = .apiKey
            }
        }
    }

    private var hasKey: Bool {
        if case .saved = coach.keyState(for: settings.provider) { true } else { false }
    }

    private var connectionRow: some View {
        VStack(alignment: .leading, spacing: SBSpace.s8) {
            Button {
                Task { await coach.testConnection(with: settings, context: context) }
            } label: {
                SBRow {
                    Text("Test connection").sbText(.bodyLarge, color: hasKey ? SBColor.text : SBColor.textMuted)
                } trailing: {
                    connectionStatus
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SBPressStyle())
            .disabled(!hasKey || coach.connectionCheck == .checking)
            .accessibilityHint(hasKey
                ? String(localized: "Sends one short request with your key")
                : String(localized: "Add an API key first"))
            .sensoryFeedback(trigger: coach.connectionCheck) { _, new in
                switch new {
                case .succeeded: .success
                case .failed: .error
                default: nil
                }
            }

            if case .failed(let message) = coach.connectionCheck {
                Text(message).sbText(.bodySmall)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, SBSpace.s14)
            }
        }
    }

    @ViewBuilder private var connectionStatus: some View {
        switch coach.connectionCheck {
        case .idle:
            SBIconView(.chevronRight, color: SBColor.textMuted)
        case .checking:
            Text("Checking…").sbText(.meta)
        case .succeeded:
            Text(String(localized: "Connected").uppercased()).sbText(.value, color: SBColor.accent)
        case .failed:
            Text("Failed").sbText(.meta)
        }
    }

    // MARK: Data

    private var data: some View {
        SBSection(title: String(localized: "Data")) {
            ShareLink(
                item: HistoryExport(container: context.container, unit: profile.unit),
                preview: SharePreview(String(localized: "Sweatbook history"))
            ) {
                SBRow {
                    Text("Export history").sbText(.bodyLarge)
                } trailing: {
                    Text("CSV").sbText(.meta)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SBPressStyle())
        }
    }
}

// MARK: - Sheets

/// Any day can start the week. The list follows the device's own week, so it reads like the
/// system calendar (Sunday first in the US, Monday first in most of Europe).
enum WeekStartOptions {
    static func radioOptions(calendar: Calendar = .current) -> [RadioOption<Int>] {
        Weekdays.ordered(calendar: calendar).map { RadioOption(value: $0, title: calendar.standaloneWeekdaySymbols[$0 - 1]) }
    }
}

private struct SettingsSheetContent: View {
    let sheet: SettingsSheet
    @Bindable var profile: UserProfile
    let onDone: () -> Void

    var body: some View {
        switch sheet {
        case .rest:
            RadioListSheet(title: String(localized: "Default rest"), options: RestOptions.radioOptions,
                           selection: profile.defaultRestSeconds, onPick: { profile.defaultRestSeconds = $0 },
                           onDone: onDone)
        case .weekStart:
            RadioListSheet(title: String(localized: "Week starts"), options: WeekStartOptions.radioOptions(),
                           selection: profile.firstWeekday, onPick: { profile.firstWeekday = $0 }, onDone: onDone)
        case .provider:
            RadioListSheet(
                title: String(localized: "Provider"),
                subtitle: String(localized: "Each provider keeps its own API key."),
                options: [
                    RadioOption(value: CoachProvider.bedrock, title: CoachProvider.bedrock.label,
                                note: String(localized: "Bedrock API key")),
                    RadioOption(value: .anthropic, title: CoachProvider.anthropic.label,
                                note: String(localized: "Anthropic API key")),
                ],
                selection: profile.coachSettings.provider,
                onPick: { profile.coachProviderRaw = $0.rawValue },
                onDone: onDone
            )
        case .apiKey:
            APIKeySheet(provider: profile.coachSettings.provider, onDone: onDone)
        case .model:
            RadioListSheet(
                title: String(localized: "Model"),
                options: CoachModelChoice.allCases.map { RadioOption(value: $0, title: $0.label, note: $0.note) },
                selection: profile.coachSettings.model,
                onPick: { profile.coachModelRaw = $0.rawValue },
                onDone: onDone
            )
        case .maxTokens:
            RadioListSheet(
                title: String(localized: "Max output tokens"),
                options: CoachSettings.maxTokenOptions.map {
                    RadioOption(value: $0, title: $0.formatted(), note: CoachSettings.maxTokensNote($0))
                },
                selection: profile.coachMaxTokens,
                onPick: { profile.coachMaxTokens = $0 },
                onDone: onDone
            )
        }
    }
}

#if DEBUG
#Preview("Settings") {
    NavigationStack { SettingsScreen() }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .preferredColorScheme(.dark)
}
#endif
