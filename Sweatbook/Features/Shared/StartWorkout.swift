import SwiftData
import SwiftUI

extension View {
    /// Starts `subject` (a workout, or a single exercise) when it's set and opens the live session.
    /// If another session is still in progress, asks whether to resume that one or end it first,
    /// and offers to save it when it's an unsaved one-off workout. `day` is the plan day it was
    /// started from, if any; an earlier one dates the session on that day.
    func startsSession(_ subject: Binding<SessionSubject?>, plannedFor day: Date? = nil) -> some View {
        modifier(StartSessionModifier(request: subject, day: day))
    }

    /// Starts `workout` as `startsSession(_:plannedFor:)` does.
    func startsWorkout(_ workout: Binding<Workout?>, plannedFor day: Date? = nil) -> some View {
        startsSession(Binding(get: { workout.wrappedValue.map(SessionSubject.workout) },
                              set: { workout.wrappedValue = $0?.workout }),
                      plannedFor: day)
    }
}

private struct StartSessionModifier: ViewModifier {
    @Binding var request: SessionSubject?
    let day: Date?

    @Environment(\.modelContext) private var context
    @Environment(\.navigate) private var navigate
    @State private var conflict: WorkoutSession?
    @State private var askingToSaveConflict = false

    func body(content: Content) -> some View {
        content
            .onChange(of: request?.id) { _, id in
                guard id != nil else { return }
                begin()
            }
            .confirmationDialog(
                String(localized: "A workout is in progress"),
                isPresented: Binding(get: { conflict != nil && !askingToSaveConflict }, set: { if !$0, !askingToSaveConflict { cancel() } }),
                titleVisibility: .visible
            ) {
                if let conflict {
                    Button(String(localized: "Resume \(conflict.name)")) {
                        let id = conflict.persistentModelID
                        cancel()
                        navigate(.liveSession(id))
                    }
                    Button(String(localized: "End it and start \(request?.name ?? "")")) {
                        if conflict.workout?.isSaved == false {
                            askingToSaveConflict = true
                        } else {
                            endConflictAndStart()
                        }
                    }
                }
                Button(String(localized: "Cancel"), role: .cancel) { cancel() }
            } message: {
                Text("Only one workout can run at a time. Ending it keeps every set you logged.")
            }
            .alert(String(localized: "Save “\(conflict?.name ?? "")” to your workouts?"), isPresented: $askingToSaveConflict) {
                Button(String(localized: "Save workout")) {
                    conflict?.workout?.isSaved = true
                    endConflictAndStart()
                }
                Button(String(localized: "Don’t save"), role: .cancel) { endConflictAndStart() }
            } message: {
                Text("Its sets stay in your history either way.")
            }
    }

    private func begin() {
        guard let subject = request else { return }
        let active = SessionActions.activeSession(in: context)
        if let active, !active.isDoing(subject) {
            conflict = active
            return
        }
        let session = active ?? SessionActions.start(subject, in: context, plannedFor: day)
        request = nil
        navigate(.liveSession(session.persistentModelID))
    }

    private func endConflictAndStart() {
        if let conflict { SessionActions.finish(conflict) }
        conflict = nil
        askingToSaveConflict = false
        begin()
    }

    /// Drops the request. A one-off workout made just for this start (unsaved, never run, not on
    /// the plan) is deleted so it doesn't linger unseen.
    private func cancel() {
        if let workout = request?.workout, !workout.isSaved, workout.sessions.isEmpty, workout.scheduledDates.isEmpty {
            context.delete(workout)
        }
        conflict = nil
        askingToSaveConflict = false
        request = nil
    }
}
