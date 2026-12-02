import SwiftData
import SwiftUI

// MARK: - Single cardio

/// A single cardio effort's running time, the screen's hero: large so it reads at a glance
/// mid-run, ticking only while running, with the target beneath it.
struct EffortClock: View {
    let stopwatch: Stopwatch
    /// "30:00", "5 km".
    let target: String

    var body: some View {
        if let runningSince = stopwatch.runningSince {
            TimelineView(.periodic(from: runningSince, by: 1)) { context in
                clock(seconds: stopwatch.elapsedSeconds(at: context.date))
            }
        } else {
            clock(seconds: stopwatch.elapsedSeconds(at: .now))
        }
    }

    private func clock(seconds: Int) -> some View {
        VStack(spacing: SBSpace.s10) {
            Text("Time").sbText(.meta)
            Text(Format.stopwatch(seconds: seconds))
                .sbText(.clock, color: stopwatch.isRunning ? SBColor.text : SBColor.textMuted)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("Target \(target)").sbText(.meta)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stopwatch.hasStarted && !stopwatch.isRunning ? String(localized: "Time, paused") : String(localized: "Time"))
        .accessibilityValue(String(localized: "\(Format.spokenDuration(seconds: seconds)), target \(target)"))
        .accessibilityAddTraits(stopwatch.isRunning ? .updatesFrequently : [])
        .accessibilityIdentifier("effort-clock")
    }
}

/// A finished single cardio effort: its time, and distance or reps when tracked, laid out
/// like the live clock so finishing doesn't move it.
struct EffortResult: View {
    let seconds: Int
    let measure: String?

    var body: some View {
        VStack(spacing: SBSpace.s10) {
            Text("Time").sbText(.meta)
            Text(Format.stopwatch(seconds: seconds)).sbText(.clock)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let measure { Text(measure).sbText(.number) }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Result"))
        .accessibilityValue([Format.spokenDuration(seconds: seconds), measure].compactMap(\.self).joined(separator: ", "))
    }
}
