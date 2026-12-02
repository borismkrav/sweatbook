import SwiftUI

/// A muscle group the default exercise picture can show — DESIGN.md §7. Raw values are the
/// seeded `MuscleGroup` keys (`LibrarySeed.groups`), so a stored group maps across by key.
enum SBMuscleGroup: String, CaseIterable {
    case chest, lats, traps
    case upperBack = "upper-back", lowerBack = "lower-back"
    case frontDelts = "front-delts", sideDelts = "side-delts", rearDelts = "rear-delts"
    case biceps, triceps, forearms
    case quads, hamstrings, glutes, adductors, abductors, calves
    case abs, obliques
    case cardio, mobility

    /// The workout type whose reserved color fills the worked muscle, so a picture reads in
    /// the same color family as the type marks: tobacco muscles, oud cardio, smoke mobility.
    var kind: SBWorkoutKind {
        switch self {
        case .cardio: .cardio
        case .mobility: .mobility
        default: .strength
        }
    }

    /// Cardio and mobility work the whole body, so their picture fills the whole figure.
    fileprivate var isWholeBody: Bool { self == .cardio || self == .mobility }

    /// Muscles drawn on the back of the figure; everything else shows the front.
    fileprivate var isOnBack: Bool {
        switch self {
        case .traps, .rearDelts, .upperBack, .lats, .lowerBack, .triceps, .glutes, .hamstrings, .calves: true
        default: false
        }
    }
}

/// Default exercise picture: a flat geometric figure in `line`, with the worked muscle group
/// filled in its workout-type color. Stands in until an exercise has its own photo.
/// Decorative; the row it sits in names the exercise.
struct SBMuscleMap: View {
    let group: SBMuscleGroup

    var body: some View {
        Canvas { context, size in
            let grid = BodyMap.grid
            let scale = min(size.width / grid.width, size.height / grid.height)
            let transform = CGAffineTransform(
                translationX: (size.width - grid.width * scale) / 2,
                y: (size.height - grid.height * scale) / 2
            ).scaledBy(x: scale, y: scale)

            for segment in group.isOnBack ? BodyMap.back : BodyMap.front {
                let worked = group.isWholeBody ? segment.isBody : segment.group == group
                context.fill(segment.path.applying(transform), with: .color(worked ? group.kind.color : SBColor.line))
            }
        }
        .aspectRatio(BodyMap.grid.width / BodyMap.grid.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - Geometry

/// The figure in a 24 × 32 grid. Paired muscles are drawn on the figure's right and mirrored.
private enum BodyMap {
    struct Segment {
        /// The muscle group that highlights this part; nil for parts no group owns (shins).
        let group: SBMuscleGroup?
        let path: Path
        /// Filled by a whole-body workout. False for the head and neck, which keep the figure legible.
        var isBody = true
    }

    static let grid = CGSize(width: 24, height: 32)

    private static let head = Path(ellipseIn: CGRect(x: 10.2, y: 0.4, width: 3.6, height: 4.2))

    static let front: [Segment] = [
        Segment(group: nil, path: head, isBody: false),
        Segment(group: nil, path: box(11.1, 4.9, 1.8, 1.6), isBody: false),
        pair(.sideDelts, capsule(4.6, 6.4, 2.0, 3.4)),
        pair(.frontDelts, capsule(7.0, 6.4, 1.8, 3.4)),
        pair(.chest, box(9.2, 6.4, 2.4, 3.8)),
        pair(.biceps, capsule(4.6, 10.2, 2.0, 4.0)),
        pair(.forearms, capsule(4.2, 14.6, 1.9, 4.2)),
        pair(.obliques, box(8.0, 10.8, 1.6, 5.0)),
        pair(.abs, [10.8, 12.6, 14.4].reduce(into: Path()) { path, y in path.addPath(box(10.0, y, 1.6, 1.4)) }),
        pair(.abductors, capsule(7.2, 16.6, 1.0, 5.4)),
        pair(.quads, box(8.6, 16.6, 2.0, 7.4)),
        pair(.adductors, polygon([(10.9, 16.6), (11.7, 16.6), (11.7, 21.4)])),
        pair(nil, capsule(8.8, 24.6, 1.8, 6.6)),
    ]

    static let back: [Segment] = [
        Segment(group: nil, path: head, isBody: false),
        Segment(group: .traps, path: polygon([(10.8, 4.9), (13.2, 4.9), (15.6, 6.8), (12, 10.4), (8.4, 6.8)])),
        pair(.rearDelts, capsule(4.6, 6.4, 2.6, 3.4)),
        pair(.upperBack, polygon([(8.2, 7.6), (11.4, 10.6), (11.4, 12.2), (8.0, 11.0)])),
        pair(.lats, polygon([(7.8, 11.6), (11.4, 12.8), (11.4, 14.0), (9.4, 14.6), (8.2, 13.6)])),
        Segment(group: .lowerBack, path: box(10.0, 15.0, 4.0, 1.5)),
        pair(.triceps, capsule(4.6, 10.2, 2.0, 4.0)),
        pair(nil, capsule(4.2, 14.6, 1.9, 4.2)),
        pair(.glutes, box(8.4, 16.9, 3.2, 3.4, radius: 1.2)),
        pair(.hamstrings, box(8.6, 20.8, 2.6, 3.4)),
        pair(.calves, capsule(8.8, 24.6, 2.0, 6.6)),
    ]

    /// A part on both sides of the body, drawn once and mirrored.
    private static func pair(_ group: SBMuscleGroup?, _ path: Path) -> Segment {
        let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: grid.width, ty: 0)
        var both = path
        both.addPath(path.applying(mirror))
        return Segment(group: group, path: both)
    }

    // MARK: Path helpers (grid units)

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat = 0.5) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
    }

    private static func capsule(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: min(w, h) / 2)
    }

    private static func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("Every muscle group") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: SBSize.Thumbnail.row * 2))], spacing: SBSpace.s16) {
            ForEach(SBMuscleGroup.allCases, id: \.self) { group in
                VStack(spacing: SBSpace.s6) {
                    SBMuscleMap(group: group)
                        .padding(SBSpace.s4)
                        .frame(width: SBSize.Thumbnail.row * 2, height: SBSize.Thumbnail.row * 2)
                        .background(SBColor.bg, in: RoundedRectangle(cornerRadius: SBRadius.box))
                    Text(group.rawValue).sbText(.meta)
                }
            }
        }
        .padding(SBLayout.sideMargin)
    }
    .background(SBColor.surface)
}
#endif
