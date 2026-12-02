import SwiftUI

/// Workout type — DESIGN.md §7. Each type owns a reserved shape and color used nowhere else.
enum SBWorkoutKind: CaseIterable {
    case strength, cardio, mobility, rest

    var color: Color {
        switch self {
        case .strength: SBColor.accent
        case .cardio: SBColor.oud
        case .mobility: SBColor.smoke
        case .rest: SBColor.textMuted
        }
    }

    var label: String {
        switch self {
        case .strength: "Strength"
        case .cardio: "Cardio"
        case .mobility: "Mobility"
        case .rest: "Rest"
        }
    }
}

/// Square = Strength · Circle = Cardio · Triangle = Mobility · Line = Rest.
/// Filled = done · outlined = planned · outlined with a filled inner shape = today.
struct SBTypeMark: View {
    enum State { case done, planned, today }

    let kind: SBWorkoutKind
    var state: State = .done
    var size: CGFloat = SBSize.Mark.m
    /// Overrides the type color, e.g. `SBColor.onAccent` on a selected chip.
    var color: Color?

    /// Inner shape of the "today" state, as a fraction of the outer shape.
    private static let todayInner: CGFloat = 0.5

    var body: some View {
        Canvas { context, canvas in
            let tint = GraphicsContext.Shading.color(color ?? kind.color)
            let rect = CGRect(origin: .zero, size: canvas)
            let line = SBStroke.hairline
            let outlineRect = rect.insetBy(dx: line / 2, dy: line / 2)

            if kind == .rest {
                var p = Path()
                p.move(to: CGPoint(x: rect.minX, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
                context.stroke(p, with: tint, lineWidth: line)
                return
            }

            switch state {
            case .done:
                context.fill(shape(in: rect), with: tint)
            case .planned:
                context.stroke(shape(in: outlineRect), with: tint, lineWidth: line)
            case .today:
                context.stroke(shape(in: outlineRect), with: tint, lineWidth: line)
                let inner = rect.width * Self.todayInner
                let innerRect = CGRect(x: rect.midX - inner / 2, y: rect.midY - inner / 2, width: inner, height: inner)
                context.fill(shape(in: innerRect), with: tint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func shape(in r: CGRect) -> Path {
        switch kind {
        case .strength:
            return Path(roundedRect: r, cornerRadius: SBRadius.box)
        case .cardio:
            return Path(ellipseIn: r)
        case .mobility:
            var p = Path()
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
            return p
        case .rest:
            return Path()
        }
    }
}

extension SBTypeMark {
    /// A mark centered in the fixed list-row column, so titles beside it align.
    func inSlot() -> some View {
        frame(width: SBSize.Mark.slot, height: SBSize.Mark.slot)
    }

    /// A mark centered in a calendar day cell.
    func inCell() -> some View {
        frame(width: SBSize.Mark.cell, height: SBSize.Mark.cell)
    }
}
