import Foundation

/// Workout time that runs only between Begin and Pause. Stored as banked time plus the moment
/// the current run started, rather than a ticking counter, so it stays right across
/// backgrounding and relaunch.
struct Stopwatch: Equatable, Sendable {
    var elapsedBeforePause: TimeInterval = 0
    var runningSince: Date?

    var isRunning: Bool { runningSince != nil }
    /// False until Begin is first pressed.
    var hasStarted: Bool { isRunning || elapsedBeforePause > 0 }

    func elapsed(at now: Date) -> TimeInterval {
        guard let runningSince else { return elapsedBeforePause }
        return elapsedBeforePause + max(0, now.timeIntervalSince(runningSince))
    }

    /// Whole seconds shown on screen at `now`.
    func elapsedSeconds(at now: Date) -> Int { Int(elapsed(at: now)) }

    mutating func start(at now: Date) {
        guard !isRunning else { return }
        runningSince = now
    }

    mutating func pause(at now: Date) {
        guard isRunning else { return }
        elapsedBeforePause = elapsed(at: now)
        runningSince = nil
    }

    /// Corrects the time to `seconds`, as when the clock was started late or never: a running
    /// stopwatch keeps counting on from the new time, a paused one waits there.
    mutating func setElapsed(_ seconds: TimeInterval, at now: Date) {
        elapsedBeforePause = max(0, seconds)
        if isRunning { runningSince = now }
    }
}
