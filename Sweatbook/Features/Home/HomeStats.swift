import SwiftData
import SwiftUI

/// Weekly volume, under the day's workouts on Home.
/// Fed by Home's queries so the screen fetches sessions once.
struct HomeStats: View {
    /// Finished sessions, oldest first.
    let finished: [WorkoutSession]
    let unit: WeightUnit
    let calendar: Calendar
    let now: Date

    private static let weeks = 6
    private static let maxBlocks = 6

    var body: some View {
        if finished.isEmpty {
            EmptyStateView(label: String(localized: "No sessions yet"),
                           message: String(localized: "Finish a workout and your weekly volume shows up here."))
        } else {
            volume
        }
    }

    // MARK: Volume

    private var volume: some View {
        let weeks = Stats.weeklyVolume(sessions: finished, weeks: Self.weeks, now: now, calendar: calendar)
        let largest = weeks.map(\.kilograms).max() ?? 0
        return SBSection(title: String(localized: "Volume / week")) {
            HStack(alignment: .bottom, spacing: SBSpace.s8) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { position, week in
                    let isCurrent = position == weeks.count - 1
                    let blocks = largest > 0 ? max(week.kilograms > 0 ? 1 : 0, Int((week.kilograms / largest * Double(Self.maxBlocks)).rounded())) : 0
                    let total = unit.displayWeight(fromKilograms: week.kilograms)
                    VStack(spacing: SBSpace.s6) {
                        Text(total.formatted(.number.precision(.fractionLength(0))))
                            .sbText(isCurrent ? .valueStrong : .value, color: isCurrent ? SBColor.text : SBColor.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        VStack(spacing: SBSize.Chart.barBlockGap) {
                            ForEach(0..<blocks, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: SBRadius.box)
                                    .fill(isCurrent ? SBColor.accent : SBColor.surfaceDeep)
                                    .frame(width: SBSize.Chart.barWidth, height: SBSize.Chart.barBlock)
                            }
                        }
                        VStack(spacing: 0) {
                            Text(week.start.formatted(.dateTime.month(.abbreviated)))
                            Text(week.start.formatted(.dateTime.day(.twoDigits)))
                        }
                        .sbText(.meta)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(localized: "Week of \(week.start.formatted(.dateTime.month(.wide).day())): \(Format.weight(kilograms: week.kilograms, unit: unit))"))
                }
            }
            .padding(.vertical, SBSpace.s16)
        }
    }
}

