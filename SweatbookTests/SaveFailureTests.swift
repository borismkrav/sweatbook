import Foundation
import SwiftData
import Testing
@testable import Sweatbook

@MainActor
struct SaveFailureTests {
    @Test func recordingAFailureCountsItAndPresentsTheAlert() {
        let reporter = SaveFailureReporter()

        reporter.record(CocoaError(.fileWriteOutOfSpace))
        reporter.record(CocoaError(.fileWriteOutOfSpace))

        #expect(reporter.failureCount == 2)
        #expect(reporter.isPresenting)
    }

    @Test func aSuccessfulSaveReportsNothing() throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        let before = SaveFailureReporter.shared.failureCount

        context.saveReportingFailure()

        #expect(SaveFailureReporter.shared.failureCount == before)
        withExtendedLifetime(container) {}
    }
}
