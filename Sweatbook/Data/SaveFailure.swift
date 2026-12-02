import Foundation
import Observation
import os
import SwiftData

/// Where a failed save is reported. Writes happen deep in model helpers that have no view to
/// show an error in, so they report here and `ContentView` presents it.
@Observable
final class SaveFailureReporter {
    static let shared = SaveFailureReporter()

    private static let logger = Logger(subsystem: "Sweatbook", category: "Persistence")

    /// Counts failures so the view can play the error haptic for each one, even back to back.
    private(set) var failureCount = 0
    var isPresenting = false

    func record(_ error: any Error) {
        Self.logger.error("Save failed: \(error.localizedDescription, privacy: .public)")
        failureCount += 1
        isPresenting = true
    }
}

extension ModelContext {
    /// Saves and, when that fails, tells the person instead of dropping the error: a set that
    /// looks logged but never reached the disk would otherwise vanish without a trace.
    func saveReportingFailure() {
        do {
            try save()
        } catch {
            SaveFailureReporter.shared.record(error)
        }
    }
}
