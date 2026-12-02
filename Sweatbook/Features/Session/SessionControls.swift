import SwiftData
import SwiftUI

// MARK: - Controls

/// Large − value + control in a bordered 60pt box, for use mid-set. With `edit`, tapping the
/// value opens a field to type it, for jumps too big to step.
struct SessionStepper: View {
    let label: String
    let value: String
    let decrement: () -> Void
    let increment: () -> Void
    var edit: (() -> Void)?
    /// Grows with the value's text so large accessibility sizes don't clip the number.
    @ScaledMetric(relativeTo: .title3) private var height = SBSize.Control.buttonLarge

    var body: some View {
        HStack(spacing: 0) {
            SBIconButton(.remove, label: String(localized: "Decrease \(label)"), action: decrement)
                .frame(maxHeight: .infinity)
            if let edit {
                Button(action: edit) {
                    valueText.frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(SBPressStyle(scales: true))
            } else {
                valueText
            }
            SBIconButton(.add, label: String(localized: "Increase \(label)"), action: increment)
                .frame(maxHeight: .infinity)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .overlay { RoundedRectangle(cornerRadius: SBRadius.box).strokeBorder(SBColor.line, lineWidth: SBStroke.hairline) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: increment()
            case .decrement: decrement()
            @unknown default: break
            }
        }
        .accessibilityActions {
            if let edit { Button(String(localized: "Type \(label.lowercased())"), action: edit) }
        }
    }

    private var valueText: some View {
        Text(value).sbText(.number).monospacedDigit()
            .fixedSize()
            .frame(maxWidth: .infinity)
    }
}

/// Rest countdown with a draining line (full at the start, empty at zero) and CANCEL.
/// Calls `onFinish` at zero (the parent plays the haptic).
struct RestTimerBar: View {
    let endsAt: Date
    let duration: Int
    let onCancel: () -> Void
    let onFinish: () -> Void

    var body: some View {
        // The clock and the line run on sibling timelines: a TimelineView nested inside another
        // only redraws when the outer one ticks, which would step the line once a second.
        HStack(spacing: SBSpace.s14) {
            Text("Rest").sbText(.meta)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = max(0, Int(endsAt.timeIntervalSince(context.date).rounded(.up)))
                Text(Format.clock(seconds: remaining)).sbText(.number).monospacedDigit()
                    .accessibilityLabel(String(localized: "Rest, \(remaining) seconds left"))
                    .accessibilityAddTraits(.updatesFrequently)
                    .onChange(of: remaining == 0) { _, done in
                        if done { onFinish() }
                    }
            }
            RestDrainLine(endsAt: endsAt, duration: duration)
            Button(String(localized: "Cancel"), action: onCancel)
                .buttonStyle(SBTextButtonStyle(color: SBColor.text))
                .accessibilityLabel(String(localized: "Cancel rest"))
        }
        .frame(minHeight: SBSize.touchTarget)
    }
}

/// The rest line: full at the start, empty at zero, shrinking toward the leading edge.
/// It redraws on its own frame-rate timeline (separate from the once-a-second clock) so it glides
/// instead of stepping; with Reduce Motion it steps once a second like the clock.
struct RestDrainLine: View {
    let endsAt: Date
    let duration: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 30 fps is plenty for a line that moves a few points a second, at half the work of 60.
    private static let smoothInterval: TimeInterval = 1.0 / 30

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : Self.smoothInterval)) { context in
            Capsule().fill(SBColor.line)
                .overlay {
                    RestDrainFill(fraction: remainingFraction(at: context.date))
                        .fill(SBColor.accent)
                        .flipsForRightToLeftLayoutDirection(true)
                }
        }
        .frame(height: SBSize.Progress.height)
        .accessibilityHidden(true)
    }

    private func remainingFraction(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        let remaining = endsAt.timeIntervalSince(date)
        // Reduce Motion steps in whole seconds, matching the clock beside it.
        let shown = reduceMotion ? remaining.rounded(.up) : remaining
        return min(1, max(0, shown / Double(duration)))
    }
}

/// The filled part of the rest line, drawn as a path. A path's edge is antialiased, so it can sit
/// between pixels; sizing a view with `frame(width:)` snaps to whole pixels, which on a line this
/// slow shows as a few visible jumps a second.
struct RestDrainFill: Shape {
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        let width = rect.width * fraction
        let fill = CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height)
        return Path(roundedRect: fill, cornerRadius: min(width, rect.height) / 2)
    }
}

/// Rest length with − / + and REST, shown between rests. The length is kept for the rest of
/// the session, including the rest that starts after each logged set.
struct RestSetter: View {
    let seconds: Int
    let adjust: (Int) -> Void
    /// Typing the length instead of stepping to it. Tapping the length calls it.
    let edit: () -> Void
    let start: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SBSpace.s14) {
                length
                Spacer(minLength: 0)
                startButton
            }
            VStack(alignment: .leading, spacing: SBSpace.s4) {
                length
                startButton
            }
        }
    }

    private var length: some View {
        HStack(spacing: SBSpace.s4) {
            SBIconButton(.remove, label: String(localized: "Shorter rest")) { adjust(-1) }
                .disabled(seconds <= SessionProgress.restRange.lowerBound)
            Button(action: edit) {
                Text(Format.rest(seconds: seconds)).sbText(.number).monospacedDigit()
                    .lineLimit(1)
                    .frame(minHeight: SBSize.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SBPressStyle(scales: true))
            SBIconButton(.add, label: String(localized: "Longer rest")) { adjust(1) }
                .disabled(seconds >= SessionProgress.restRange.upperBound)
        }
        .frame(minHeight: SBSize.touchTarget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Rest length"))
        .accessibilityValue(seconds > 0 ? Format.spokenDuration(seconds: seconds) : Format.rest(seconds: seconds))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: adjust(1)
            case .decrement: adjust(-1)
            @unknown default: break
            }
        }
        .accessibilityActions {
            Button(String(localized: "Type rest length"), action: edit)
        }
    }

    private var startButton: some View {
        Button(String(localized: "Rest"), action: start)
            .buttonStyle(SBOutlineAccentButtonStyle())
            .disabled(seconds == 0)
            .accessibilityLabel(String(localized: "Start rest"))
    }
}

/// Workout time with BEGIN, then PAUSE / RESUME. It ticks only while running, aligned to the
/// stopwatch's own seconds.
struct StopwatchBar: View {
    let stopwatch: Stopwatch
    let toggle: () -> Void

    /// One row while it fits; at large text sizes the label, time and button stack instead of
    /// squeezing the time.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SBSpace.s14) {
                clock(stacked: false)
                Spacer(minLength: 0)
                button
            }
            VStack(alignment: .leading, spacing: SBSpace.s8) {
                clock(stacked: true)
                button
            }
        }
        .frame(minHeight: SBSize.touchTarget)
    }

    @ViewBuilder private func clock(stacked: Bool) -> some View {
        if let runningSince = stopwatch.runningSince {
            TimelineView(.periodic(from: runningSince, by: 1)) { context in
                time(seconds: stopwatch.elapsedSeconds(at: context.date), stacked: stacked)
            }
        } else {
            time(seconds: stopwatch.elapsedSeconds(at: .now), stacked: stacked)
        }
    }

    private var button: some View {
        Button(buttonTitle, action: toggle)
            .buttonStyle(SBOutlineAccentButtonStyle())
            .fixedSize()
            .accessibilityLabel(buttonLabel)
            .accessibilityIdentifier("stopwatch-toggle")
    }

    private func time(seconds: Int, stacked: Bool) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: SBSpace.s4))
                             : AnyLayout(HStackLayout(spacing: SBSpace.s14))
        return layout {
            Text("Workout").sbText(.meta).fixedSize()
            Text(Format.stopwatch(seconds: seconds))
                .sbText(.number, color: stopwatch.isRunning ? SBColor.text : SBColor.textMuted)
                .monospacedDigit()
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stopwatch.isRunning ? String(localized: "Workout time") : String(localized: "Workout time, paused"))
        .accessibilityValue(Format.spokenDuration(seconds: seconds))
        .accessibilityAddTraits(stopwatch.isRunning ? .updatesFrequently : [])
    }

    private var buttonTitle: String {
        if stopwatch.isRunning { return String(localized: "Pause") }
        return stopwatch.hasStarted ? String(localized: "Resume") : String(localized: "Begin")
    }

    private var buttonLabel: String {
        if stopwatch.isRunning { return String(localized: "Pause workout") }
        return stopwatch.hasStarted ? String(localized: "Resume workout") : String(localized: "Begin workout")
    }
}

/// A finished session's total time, where the stopwatch sits while live.
struct FinishedTimeBar: View {
    let seconds: Int

    var body: some View {
        HStack(spacing: SBSpace.s14) {
            Text("Workout").sbText(.meta)
            Text(Format.stopwatch(seconds: seconds)).sbText(.number, color: SBColor.textMuted)
                .monospacedDigit()
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: SBSize.touchTarget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Workout time"))
        .accessibilityValue(Format.spokenDuration(seconds: seconds))
    }
}
