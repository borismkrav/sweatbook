import SwiftData
import SwiftUI

#if DEBUG
/// A started "Lower body" session, or with `cardio` a single exercise of that key planned on its
/// own; `prepare` moves it into the state a preview shows.
@MainActor private func previewSession(
    cardio: String? = nil, _ prepare: (WorkoutSession, SessionState, ModelContext) -> Void = { _, _, _ in }
) -> some View {
    let container = SampleData.previewContainer()
    let context = container.mainContext
    let subject: SessionSubject? = if let cardio {
        (try? context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.key == cardio })).first)
            .map { .exercise(Planner.plan($0, on: .now, in: context)) }
    } else {
        (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.name == "Lower body" })).first)
            .map { .workout($0) }
    }
    let session = subject.map { SessionActions.start($0, in: context) }
    if let session, let state = SessionActions.state(of: session, in: context) { prepare(session, state, context) }
    return NavigationStack {
        if let session { LiveSessionScreen(sessionID: session.persistentModelID) }
    }
    .modelContainer(container)
    .preferredColorScheme(.dark)
}

#Preview("Not begun") {
    previewSession()
}

#Preview("Running, resting") {
    previewSession { session, state, _ in
        SessionActions.begin(state, at: .now.addingTimeInterval(-754))
        SessionActions.startRest(session, state: state, seconds: 90)
    }
}

#Preview("Paused") {
    previewSession { _, state, _ in
        SessionActions.begin(state, at: .now.addingTimeInterval(-1_330))
        SessionActions.pause(state)
    }
}

#Preview("Finished, reviewing") {
    previewSession { session, state, context in
        SessionActions.begin(state, at: .now.addingTimeInterval(-2_400))
        if let entry = SessionProgress.entries(for: session).first {
            context.insert(LoggedSet(session: session, entry: entry, index: 0, weightKilograms: 60, reps: 10))
        }
        SessionActions.finish(session)
    }
}

#Preview("Drop sets, then a superset") {
    previewSession { session, state, _ in
        let entries = SessionProgress.entries(for: session)
        guard entries.count >= 3 else { return }
        let top = SetTarget(reps: 8, weightKilograms: 100, note: "RPE 9")
        entries[0].setTargets = [
            SetTarget(kind: .warmUp, reps: 10, weightKilograms: 60), top,
            SetTarget(kind: .drop, reps: 10, weightKilograms: 80), SetTarget(kind: .amrap, weightKilograms: 60),
        ]
        entries[0].note = "3-1-1 tempo"
        entries[1].groupKey = "A"
        entries[2].groupKey = "A"
        SessionActions.begin(state)
    }
}

#Preview("Single cardio, not begun") {
    previewSession(cardio: "elliptical")
}

#Preview("Single cardio, running") {
    previewSession(cardio: "run") { _, state, _ in SessionActions.begin(state, at: .now.addingTimeInterval(-1_215)) }
}

#Preview("Single cardio, finished") {
    previewSession(cardio: "run") { session, state, _ in
        SessionActions.begin(state, at: .now.addingTimeInterval(-1_815))
        if let entry = SessionProgress.entries(for: session).first {
            SessionActions.recordEffort(of: entry, value: SetValue(meters: 5_200), in: session, state: state)
        }
        SessionActions.finish(session)
    }
}

#Preview("Single cardio, largest text") {
    previewSession(cardio: "run") { _, state, _ in SessionActions.begin(state) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("Largest text") {
    previewSession { _, state, _ in SessionActions.begin(state) }
        .dynamicTypeSize(.accessibility5)
}
#endif
