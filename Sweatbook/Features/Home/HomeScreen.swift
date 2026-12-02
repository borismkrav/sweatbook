import SwiftData
import SwiftUI

/// 01 Home — the day's planned workouts with Start (or Resume for one in progress), then
/// weekly volume.
struct HomeScreen: View {
    var now: Date = .now

    @Environment(\.navigate) private var navigate
    @Query private var profiles: [UserProfile]
    @Query(filter: #Predicate<Workout> { !$0.isArchived }) private var workouts: [Workout]
    @Query private var scheduled: [ScheduledWorkout]
    @Query private var skipped: [SkippedOccurrence]
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]

    @State private var choosingWorkout = false
    @State private var starting: SessionSubject?
    /// Picked in the sheet; started once the sheet is gone, since starting may ask about a running session.
    @State private var picked: Workout?

    private var unit: WeightUnit { profiles.first?.unit ?? .pounds }
    private var active: WorkoutSession? { sessions.last { !$0.isFinished } }

    private var calendar: Calendar { UserProfile.calendar(for: profiles.first) }

    private var items: [PlanItem] {
        Planner.items(on: now, workouts: workouts, scheduled: scheduled, sessions: sessions, skipped: skipped, now: now)
            .filter { item in active.map { !$0.isDoing(item.subject) } ?? true }
    }

    var body: some View {
        SBScreen {
            SBHeader(String(localized: "Sweatbook"))
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                Text("Today").sbText(.display)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, SBLayout.headerGap)

                VStack(spacing: SBSpace.s16) {
                    if let active { ActiveSessionCard(session: active, now: now) }
                    ForEach(items) { item in plannedCard(item) }
                    if active == nil && items.isEmpty { nothingPlanned }
                }
                .padding(.top, SBSpace.s24)

                HomeStats(finished: sessions.filter(\.isFinished), unit: unit, calendar: calendar, now: now)
                    .padding(.top, SBLayout.sectionGap)
            }
        }
        .sbSheet(isPresented: $choosingWorkout, onDismiss: {
            starting = picked.map(SessionSubject.workout)
            picked = nil
        }) {
            RadioListSheet(
                title: String(localized: "Start a workout"),
                options: workouts.filter(\.isSaved).sorted { $0.name < $1.name }.map {
                    RadioOption(value: $0.persistentModelID, title: $0.name, note: $0.summary())
                },
                selection: nil,
                onPick: { id in picked = workouts.first { $0.persistentModelID == id } },
                onDone: { choosingWorkout = false }
            )
        }
        .startsSession($starting)
    }

    // MARK: Cards

    private func plannedCard(_ item: PlanItem) -> some View {
        let isDone = item.state == .done
        // A single exercise is never a workout, so only an unsaved one-off workout offers saving.
        let unsavedWorkout = item.subject.workout.flatMap { $0.isSaved ? nil : $0 }
        return SBCard {
            VStack(alignment: .leading, spacing: 0) {
                if isDone, let session = item.session {
                    Button { navigate(.liveSession(session.persistentModelID)) } label: {
                        HStack(spacing: SBSpace.s12) {
                            cardTitle(item)
                            SBIconView(.chevronRight, color: SBColor.textMuted).accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SBPressStyle())
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(item.subject.workout == nil
                                       ? String(localized: "Opens the finished session")
                                       : String(localized: "Opens the finished workout"))
                    .accessibilityIdentifier("open-\(item.name)")
                } else {
                    cardTitle(item)
                }

                if isDone, let unsavedWorkout {
                    Text("One-off workout · not in your workouts yet").sbText(.bodySmall)
                        .padding(.top, SBSpace.s12)
                    Button(String(localized: "Save workout")) { unsavedWorkout.isSaved = true }
                        .buttonStyle(.sbSecondary)
                        .padding(.top, SBSpace.s12)
                }

                if !isDone {
                    exercisePreview(item.subject.entries)
                    Button { starting = item.subject } label: {
                        HStack(spacing: SBLayout.iconGap) {
                            SBIconView(.play, size: SBSize.Icon.m, color: SBColor.onAccent)
                            Text("Start workout")
                        }
                    }
                    .buttonStyle(.sbPrimary)
                    .accessibilityIdentifier("start-\(item.name)")
                    .padding(.top, SBSpace.s16)
                }
            }
        }
    }

    private func cardTitle(_ item: PlanItem) -> some View {
        VStack(alignment: .leading, spacing: SBSpace.s8) {
            Text(item.name).sbText(.heading)
                .accessibilityAddTraits(.isHeader)
            Text(item.summary).sbText(.meta)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Exercises shown on the card before "+ N more".
    private static let previewCount = 3

    @ViewBuilder private func exercisePreview(_ entries: [WorkoutExercise]) -> some View {
        VStack(spacing: 0) {
            ForEach(entries.prefix(Self.previewCount)) { entry in
                SBValueRow(title: entry.name, value: entry.scheme(unit: unit), size: .compact)
            }
        }
        .sbRuleAbove()
        .padding(.top, SBSpace.s16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "First exercises"))

        let remaining = entries.count - Self.previewCount
        if remaining > 0 {
            Text("+ \(remaining) more").sbText(.meta)
                .padding(.top, SBSpace.s10)
        }
    }

    private var nothingPlanned: some View {
        SBCard {
            VStack(alignment: .leading, spacing: SBSpace.s12) {
                SBEyebrow(String(localized: "Nothing planned"), mark: .rest)
                Text(workouts.contains(where: \.isSaved)
                     ? String(localized: "A rest day, or pick a workout to do anyway.")
                     : String(localized: "Build your first workout, or ask Coach to build one."))
                    .sbText(.body, color: SBColor.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if workouts.contains(where: \.isSaved) {
                    Button(String(localized: "Choose a workout")) { choosingWorkout = true }
                        .buttonStyle(.sbSecondary)
                        .padding(.top, SBSpace.s4)
                }
                Button(String(localized: "Build a workout")) {
                    navigate(.workoutBuilder(WorkoutBuilderRoute()))
                }
                .buttonStyle(.sbDashed)
            }
        }
    }
}

/// The workout in progress, with Resume. Its own view so it queries only this session's state.
private struct ActiveSessionCard: View {
    let session: WorkoutSession
    let now: Date

    @Environment(\.navigate) private var navigate
    @Query private var states: [SessionState]

    init(session: WorkoutSession, now: Date) {
        self.session = session
        self.now = now
        _states = Query(filter: SessionState.belonging(to: session.persistentModelID))
    }

    var body: some View {
        SBCard {
            VStack(alignment: .leading, spacing: 0) {
                Text(session.name).sbText(.heading)
                    .accessibilityAddTraits(.isHeader)
                Text(progressLine).sbText(.meta)
                    .padding(.top, SBSpace.s8)
                Button {
                    navigate(.liveSession(session.persistentModelID))
                } label: {
                    HStack(spacing: SBLayout.iconGap) {
                        SBIconView(.play, size: SBSize.Icon.m, color: SBColor.onAccent)
                        Text("Resume workout")
                    }
                }
                .buttonStyle(.sbPrimary)
                .padding(.top, SBSpace.s16)
            }
        }
    }

    /// "Strength · In progress · 2 of 5 exercises · 12 min", the minutes from the session's stopwatch.
    private var progressLine: String {
        let state = states.first
        let entries = SessionProgress.entries(for: session)
        let done = entries.filter { SessionProgress.isComplete($0, in: session, state: state) }.count
        let minutes = (state?.stopwatch.elapsedSeconds(at: now) ?? 0) / 60
        let progress = String(localized: "In progress · \(done) of \(entries.count) exercises · \(Format.minutes(max(0, minutes)))")
        return "\(session.type.label) · \(progress)"
    }
}

#if DEBUG
#Preview("Home") {
    NavigationStack { HomeScreen() }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .preferredColorScheme(.dark)
}

#Preview("Home · empty") {
    NavigationStack { HomeScreen() }
        .modelContainer((try? Persistence.makeInMemoryContainer()) ?? SampleData.previewContainer())
        .environment(CoachService())
        .preferredColorScheme(.dark)
}

#Preview("Home · largest text") {
    NavigationStack { HomeScreen() }
        .modelContainer(SampleData.previewContainer())
        .environment(CoachService())
        .environment(\.dynamicTypeSize, .accessibility5)
        .preferredColorScheme(.dark)
}
#endif
