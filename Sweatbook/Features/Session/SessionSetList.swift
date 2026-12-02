import SwiftData
import SwiftUI

// MARK: - Exercise header

/// One segment per exercise: done, in play now (the exercise, or its whole superset or circuit) or to come.
struct SessionProgressBar: View {
    let entries: [WorkoutExercise]
    let shown: Range<Int>
    let session: WorkoutSession
    let state: SessionState

    var body: some View {
        HStack(spacing: SBSize.Progress.segmentGap) {
            ForEach(Array(entries.enumerated()), id: \.element.persistentModelID) { position, item in
                Capsule()
                    .fill(color(for: item, at: position))
                    .frame(height: SBSize.Progress.height)
            }
        }
        .padding(.top, SBSpace.s12)
        .accessibilityHidden(true)
    }

    private func color(for item: WorkoutExercise, at position: Int) -> Color {
        if SessionProgress.isComplete(item, in: session, state: state) { return SBColor.textMuted }
        return shown.contains(position) ? SBColor.accent : SBColor.line
    }
}

/// The exercise's name and note. In a superset both names show, a size down so the pair fits;
/// the one not being logged is muted and makes itself current when tapped.
struct ExerciseTitle: View {
    let entry: WorkoutExercise
    let isGrouped: Bool
    let isActive: Bool
    /// The other exercise's name, when this one is in a superset.
    let partner: String?
    let activate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SBSpace.s8) {
            if isActive {
                name
            } else {
                Button(action: activate) { name.contentShape(Rectangle()) }
                    .buttonStyle(SBPressStyle())
                    .accessibilityHint(String(localized: "Logs this exercise next"))
            }
            if !entry.note.isEmpty {
                Text(entry.note).sbText(.bodySmall)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var name: some View {
        Text(entry.name)
            .sbText(isGrouped ? .title : .display, color: isActive ? SBColor.text : SBColor.textMuted)
            .frame(maxWidth: .infinity, minHeight: isActive ? nil : SBSize.touchTarget, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(partner.map { String(localized: "Superset with \($0)") } ?? "")
    }
}

// MARK: - Circuit

/// A circuit's round, above the exercise being logged: every exercise in order, the current one
/// in tobacco and the finished ones muted with a check. Tapping one logs it next. It scrolls
/// sideways when the names don't fit, keeping the current one in view.
struct CircuitStrip: View {
    let entries: [WorkoutExercise]
    let circuit: Range<Int>
    let index: Int
    let session: WorkoutSession
    let state: SessionState
    let select: (Int) -> Void

    var body: some View {
        let round = SessionProgress.round(of: circuit, in: entries, session: session, state: state)
        VStack(alignment: .leading, spacing: SBSpace.s4) {
            HStack(spacing: SBLayout.iconGapCompact) {
                SBIconView(.circuit, size: SBSize.Icon.s, color: SBColor.accent)
                Text("Circuit · round \(round.current) of \(round.total)").sbText(.eyebrow)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: SBSpace.s16) {
                        ForEach(Array(zip(circuit, entries[circuit])), id: \.1.persistentModelID) { position, item in
                            station(item, at: position).id(position)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                // Runs to the screen edges so a name past the margin reads as more to scroll.
                .contentMargins(.horizontal, SBLayout.sideMargin, for: .scrollContent)
                .padding(.horizontal, -SBLayout.sideMargin)
                .onChange(of: index, initial: true) { _, current in
                    withAnimation(SBMotion.standard) { reader.scrollTo(current, anchor: .center) }
                }
            }
        }
    }

    private func station(_ item: WorkoutExercise, at position: Int) -> some View {
        let isCurrent = position == index
        let isDone = SessionProgress.isComplete(item, in: session, state: state)
        return Button { select(position) } label: {
            HStack(spacing: SBLayout.iconGapCompact) {
                if isDone { SBIconView(.done, size: SBSize.Icon.s, color: SBColor.textMuted) }
                Text(item.name)
                    .sbText(isCurrent ? .itemTitleStrong : .itemTitle,
                            color: isCurrent ? SBColor.accent : isDone ? SBColor.textMuted : SBColor.text)
                    .fixedSize()
            }
            .frame(minHeight: SBSize.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
        .disabled(isCurrent)
        .accessibilityValue(isCurrent ? String(localized: "current") : isDone ? String(localized: "done") : "")
        .accessibilityHint(isCurrent ? "" : String(localized: "Logs this exercise next"))
    }
}

// MARK: - Set list

/// The exercise's sets this session (DESIGN.md §12). It doesn't scroll on its own: it scrolls with
/// the rest of the session above the pinned controls.
struct SetList: View {
    let entry: WorkoutExercise
    let session: WorkoutSession
    let state: SessionState
    let current: SetValue
    let unit: WeightUnit
    /// A finished session lists only what was logged, with no upcoming sets to add or remove.
    let isReviewing: Bool
    /// False for the other exercise of a superset: its next set waits, styled as upcoming.
    let isActive: Bool
    /// A superset column: tighter rows, and Add / Remove set stack when they don't fit side by side.
    let isCompact: Bool
    let onEdit: (LoggedSet) -> Void
    let onDelete: (LoggedSet) -> Void
    let onAddSet: () -> Void
    let onRemoveSet: () -> Void

    var body: some View {
        let logged = SessionProgress.sets(of: entry, in: session)
        let count = isReviewing ? logged.count : SessionProgress.rowCount(of: entry, in: session, state: state)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<count, id: \.self) { setIndex in
                row(setIndex, logged: logged)
            }
            if !isReviewing {
                setCountButtons
            } else if logged.isEmpty {
                Text("No sets logged").sbText(.body, color: SBColor.textMuted)
                    .frame(maxWidth: .infinity, minHeight: SBSize.Control.row, alignment: .leading)
            }
        }
    }

    /// ADD SET on the left; REMOVE SET on the right while there is an upcoming set to take away.
    private var setCountButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SBSpace.s16) {
                addSetButton
                Spacer(minLength: 0)
                removeSetButton
            }
            VStack(alignment: .leading, spacing: 0) {
                addSetButton
                removeSetButton
            }
        }
    }

    private var addSetButton: some View {
        Button(action: onAddSet) {
            HStack(spacing: isCompact ? SBSpace.s10 : SBSpace.s16) {
                SBIconView(.add, size: SBSize.Icon.s, color: SBColor.accent)
                    .frame(width: SBSize.SetList.numberColumn, alignment: .leading)
                Text("Add set").sbText(.buttonSmall, color: SBColor.accent).fixedSize()
            }
            .frame(minHeight: SBSize.Control.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(SBPressStyle())
    }

    @ViewBuilder private var removeSetButton: some View {
        if SessionProgress.canRemoveSet(of: entry, in: session, state: state) {
            Button(action: onRemoveSet) {
                HStack(spacing: isCompact ? SBSpace.s10 : SBLayout.iconGap) {
                    SBIconView(.remove, size: SBSize.Icon.s, color: SBColor.textMuted)
                        .frame(width: isCompact ? SBSize.SetList.numberColumn : nil, alignment: .leading)
                    Text("Remove set").sbText(.buttonSmall, color: SBColor.textMuted).fixedSize()
                }
                .frame(minHeight: SBSize.Control.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(SBPressStyle())
            .accessibilityHint(String(localized: "Removes the last upcoming set from this session"))
        }
    }

    @ViewBuilder private func row(_ setIndex: Int, logged: [LoggedSet]) -> some View {
        let target = entry.setTarget(at: setIndex)
        if setIndex < logged.count {
            let set = logged[setIndex]
            Button { onEdit(set) } label: {
                SetRow(number: setIndex + 1, detail: detail(set.value), tag: target.tag, state: .done, isCompact: isCompact)
            }
            .buttonStyle(SBPressStyle())
            .contextMenu {
                Button(String(localized: "Delete set"), systemImage: "trash", role: .destructive) { onDelete(set) }
            }
            .accessibilityHint(String(localized: "Edits this set"))
            .accessibilityActions {
                Button(String(localized: "Delete set")) { onDelete(set) }
            }
        } else if setIndex == logged.count {
            SetRow(number: setIndex + 1, detail: detail(current), tag: target.tag, state: isActive ? .current : .pending,
                   isCompact: isCompact)
        } else {
            SetRow(number: setIndex + 1, detail: detail(planned: target), tag: target.tag, state: .pending, isCompact: isCompact)
        }
    }

    private func detail(_ value: SetValue) -> String {
        switch entry.tracking {
        case .weightReps: "\(Format.weight(kilograms: value.weightKilograms ?? 0, unit: unit)) × \(value.reps ?? 0)"
        default: value.formatted(entry.tracking, unit: unit)
        }
    }

    /// An upcoming set as planned, with its rep range or AMRAP: "60 kg × 8–12", "40 kg × MAX".
    private func detail(planned target: SetTarget) -> String {
        guard entry.tracking == .weightReps else { return target.valueText(tracking: entry.tracking, unit: unit) }
        return "\(Format.weight(kilograms: target.weightKilograms ?? 0, unit: unit)) × \(target.repsText)"
    }
}

struct SetRow: View {
    enum State { case done, current, pending }

    let number: Int
    let detail: String
    /// The set's kind and note from the plan ("Drop", "Warm-up · Easy"), shown under the numbers.
    let tag: String?
    let state: State
    /// In a superset column the numbers sit closer and a long value shrinks to fit rather than wrap.
    var isCompact = false

    var body: some View {
        HStack(spacing: isCompact ? SBSpace.s10 : SBSpace.s16) {
            Text("\(number)")
                .sbText(.value, color: state == .current ? SBColor.accent : SBColor.textMuted)
                .frame(width: SBSize.SetList.numberColumn, alignment: .leading)
            VStack(alignment: .leading, spacing: SBSpace.s4) {
                Text(detail)
                    .sbText(state == .current ? .title : .itemTitle, color: state == .current ? SBColor.text : SBColor.textMuted)
                    .lineLimit(isCompact ? 1 : nil)
                    .minimumScaleFactor(isCompact ? 0.6 : 1)
                if let tag {
                    Text(tag).sbText(.meta, color: state == .current ? SBColor.accent : SBColor.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: state == .current ? SBSize.Control.rowLarge : SBSize.Control.row)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let status = switch state {
        case .done: String(localized: "logged")
        case .current: String(localized: "current")
        case .pending: String(localized: "upcoming")
        }
        var parts = [String(localized: "Set \(number), \(status), \(detail)")]
        if let tag { parts.append(tag) }
        return parts.joined(separator: ", ")
    }
}
