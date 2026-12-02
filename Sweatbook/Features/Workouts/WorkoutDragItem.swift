import CoreTransferable
import SwiftData
import UniformTypeIdentifiers

/// What a workout row carries when it's long-pressed and dragged onto a folder header on Workouts.
/// The drop reads the workout IDs from the in-app drag session rather than decoding this payload:
/// a workout that hasn't been saved yet only has a temporary ID, which doesn't survive encoding.
nonisolated struct WorkoutDragItem: Codable, Hashable, Sendable, Transferable {
    let workoutID: PersistentIdentifier

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}
