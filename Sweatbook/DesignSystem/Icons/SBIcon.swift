import SwiftUI

/// Icon set — DESIGN.md §7. One meaning per icon; never reuse an icon for something else.
///
/// Geometry is copied from the canvas artboards, in each icon's own design grid.
/// Strokes stay at their token width at any size.
enum SBIcon: CaseIterable {
    // Tabs
    case home, plan, coach, settings
    // Library
    case exercises, workouts, equipment, categories, folder
    // Comparison with last time
    case moreThanLast, sameAsLast, lessThanLast
    // Actions
    case more, dictation, submit, add, remove, done, close, takePhoto, photoLibrary, delete, search, regenerate
    // Supersets and circuits
    case link, circuit
    // Navigation
    case back, chevronLeft, chevronRight, chevronDown, send, play

    /// How an icon is drawn.
    enum Variant {
        /// Line drawing (inactive tab, default).
        case outline
        /// Solid drawing (active tab).
        case filled
        /// Coach only: ring with a solid center dot, used in-screen to mark Coach features.
        case mark
    }

    /// Design grid the geometry is drawn in.
    var grid: CGSize {
        switch self {
        case .home, .plan, .coach, .settings, .takePhoto, .photoLibrary, .delete, .regenerate:
            CGSize(width: 16, height: 16)
        case .exercises, .workouts, .equipment, .categories, .moreThanLast, .sameAsLast, .lessThanLast,
             .add, .remove, .search, .link, .circuit:
            CGSize(width: 14, height: 14)
        case .folder: CGSize(width: 20, height: 14)
        case .more: CGSize(width: 16, height: 4)
        case .dictation: CGSize(width: 12, height: 18)
        case .done: CGSize(width: 16, height: 12)
        case .close: CGSize(width: 18, height: 18)
        case .back: CGSize(width: 10, height: 18)
        case .chevronLeft, .chevronRight: CGSize(width: 7, height: 12)
        case .chevronDown: CGSize(width: 10, height: 6)
        case .send: CGSize(width: 14, height: 10)
        case .submit: CGSize(width: 10, height: 12)
        case .play: CGSize(width: 14, height: 16)
        }
    }

    /// Default drawn size (the longer side), as on the canvas.
    var defaultSize: CGFloat {
        switch self {
        case .home, .plan, .coach, .settings, .takePhoto, .photoLibrary, .delete, .regenerate, .more, .done:
            SBSize.Icon.l
        case .exercises, .workouts, .equipment, .categories, .moreThanLast, .sameAsLast, .lessThanLast,
             .add, .remove, .search, .send, .close, .link, .circuit:
            SBSize.Icon.m
        case .chevronLeft, .chevronRight, .submit:
            SBSize.Icon.s
        case .chevronDown:
            SBSize.Icon.xs
        case .folder:
            SBSize.Icon.xl
        case .dictation, .back:
            SBSize.Icon.tall
        case .play:
            SBSize.Icon.l
        }
    }
}

/// Draws an `SBIcon`. Decorative by default; give the surrounding control an accessibility label.
struct SBIconView: View {
    let icon: SBIcon
    var variant: SBIcon.Variant = .outline
    var size: CGFloat?
    var color: Color = SBColor.text

    init(_ icon: SBIcon, variant: SBIcon.Variant = .outline, size: CGFloat? = nil, color: Color = SBColor.text) {
        self.icon = icon
        self.variant = variant
        self.size = size
        self.color = color
    }

    private var frame: CGSize {
        let longest = size ?? icon.defaultSize
        let grid = icon.grid
        let scale = longest / max(grid.width, grid.height)
        return CGSize(width: grid.width * scale, height: grid.height * scale)
    }

    var body: some View {
        Canvas { context, canvasSize in
            let scale = canvasSize.width / icon.grid.width
            var drawer = IconDrawer(context: context, scale: scale, color: color)
            drawer.draw(icon, variant)
        }
        .frame(width: frame.width, height: frame.height)
        .accessibilityHidden(true)
    }
}

// MARK: - Geometry

private struct IconDrawer {
    var context: GraphicsContext
    let scale: CGFloat
    let color: Color

    private var transform: CGAffineTransform { CGAffineTransform(scaleX: scale, y: scale) }

    func stroke(_ path: Path, _ width: CGFloat = SBStroke.hairline, cap: CGLineCap = .butt, join: CGLineJoin = .miter) {
        context.stroke(path.applying(transform), with: .color(color),
                       style: StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: join))
    }

    func fill(_ path: Path) {
        context.fill(path.applying(transform), with: .color(color))
    }

    /// Punches a hole through what's already drawn, so the background shows through.
    func knockout(_ path: Path, stroke width: CGFloat? = nil) {
        var c = context
        c.blendMode = .destinationOut
        if let width {
            c.stroke(path.applying(transform), with: .color(.black), lineWidth: width)
        } else {
            c.fill(path.applying(transform), with: .color(.black))
        }
    }

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    mutating func draw(_ icon: SBIcon, _ variant: SBIcon.Variant) {
        let filled = variant == .filled
        switch icon {
        case .home:
            if filled {
                fill(polyline([(8, 0.8), (15.5, 7.5), (13.5, 7.5), (13.5, 15), (2.5, 15), (2.5, 7.5), (0.5, 7.5)], closed: true))
                knockout(box(6.5, 10.5, 3, 4.5))
            } else {
                stroke(polyline([(0.8, 7.6), (8, 1.4), (15.2, 7.6)]), cap: .round, join: .round)
                stroke(polyline([(3, 5.6), (3, 14.5), (13, 14.5), (13, 5.6)]), join: .round)
                stroke(polyline([(6.5, 14.5), (6.5, 10.5), (9.5, 10.5), (9.5, 14.5)]))
            }

        case .plan:
            let tabs = lines([(5, 0.5, 5, 4), (11, 0.5, 11, 4)])
            let binding = lines([(1, 6.5, 15, 6.5)])
            if filled {
                fill(box(1, 2.5, 14, 12.5))
                knockout(binding, stroke: SBStroke.hairline)
                knockout(tabs, stroke: SBStroke.hairline)
            } else {
                stroke(box(1.5, 2.5, 13, 12))
                stroke(lines([(1.5, 6.5, 14.5, 6.5)]))
                stroke(tabs)
            }

        case .coach:
            switch variant {
            case .filled:
                fill(circle(8, 8, 7.5))
                knockout(circle(8, 8, 2.5))
            case .mark:
                stroke(circle(8, 8, 7))
                fill(circle(8, 8, 2.5))
            case .outline:
                stroke(circle(8, 8, 7))
                stroke(circle(8, 8, 2.5))
            }

        case .settings:
            stroke(lines([(0, 3, 16, 3), (0, 8, 16, 8), (0, 13, 16, 13)]))
            for (x, y) in [(4.5, 3.0), (11.0, 8.0), (6.5, 13.0)] {
                knockout(circle(x, y, 2))
                if filled { fill(circle(x, y, 2.5)) } else { stroke(circle(x, y, 2)) }
            }

        case .exercises:
            stroke(lines([(3.5, 7, 10.5, 7)]))
            fill(Path(roundedRect: CGRect(x: 1, y: 3.5, width: 2.5, height: 7), cornerRadius: 1))
            fill(Path(roundedRect: CGRect(x: 10.5, y: 3.5, width: 2.5, height: 7), cornerRadius: 1))

        case .workouts:
            stroke(polyline([(7, 1.5), (13, 5), (7, 8.5), (1, 5)], closed: true), join: .round)
            stroke(polyline([(1, 8.5), (7, 12), (13, 8.5)]), join: .round)

        case .equipment:
            stroke(polyline([(7, 1), (12.2, 4), (12.2, 10), (7, 13), (1.8, 10), (1.8, 4)], closed: true))
            fill(circle(7, 7, 1.5))

        case .categories:
            stroke(polyline([(1, 1), (7.5, 1), (13, 6.5), (6.5, 13), (1, 7.5)], closed: true), join: .round)
            stroke(circle(4.5, 4.5, 1.25))

        case .folder:
            stroke(polyline([(2.5, 1.5), (7.5, 1.5), (9, 3.5), (17.5, 3.5), (17.5, 12.5), (2.5, 12.5)], closed: true))

        case .more:
            for x in [2.0, 8.0, 14.0] { fill(circle(x, 2, 1.25)) }

        case .moreThanLast:
            stroke(lines([(7, 12, 7, 2)]), SBStroke.emphasis)
            stroke(polyline([(3, 6), (7, 2), (11, 6)]), SBStroke.emphasis)

        case .sameAsLast:
            stroke(lines([(3, 5, 11, 5), (3, 9, 11, 9)]), SBStroke.emphasis)

        case .lessThanLast:
            stroke(lines([(7, 2, 7, 12)]), SBStroke.emphasis)
            stroke(polyline([(3, 8), (7, 12), (11, 8)]), SBStroke.emphasis)

        case .dictation:
            fill(Path(roundedRect: CGRect(x: 3, y: 1, width: 6, height: 10), cornerRadius: 3))
            var cradle = Path()
            cradle.addArc(center: CGPoint(x: 6, y: 8), radius: 5, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            cradle.move(to: CGPoint(x: 6, y: 13))
            cradle.addLine(to: CGPoint(x: 6, y: 17))
            stroke(cradle, SBStroke.emphasis)

        case .submit:
            stroke(lines([(5, 1, 5, 12)]), SBStroke.emphasis)
            stroke(polyline([(1, 5), (5, 1), (9, 5)]), SBStroke.emphasis)

        case .add:
            stroke(lines([(7, 0, 7, 14), (0, 7, 14, 7)]))

        case .remove:
            stroke(lines([(0, 7, 14, 7)]))

        case .done:
            stroke(polyline([(1, 6), (6, 11), (15, 1)]), SBStroke.emphasis)

        case .close:
            stroke(lines([(2, 2, 16, 16), (16, 2, 2, 16)]), SBStroke.emphasis)

        case .takePhoto:
            stroke(polyline([(1.5, 4.5), (4.5, 4.5), (5.75, 2.5), (10.25, 2.5), (11.5, 4.5), (14.5, 4.5), (14.5, 13.5), (1.5, 13.5)],
                            closed: true), join: .round)
            stroke(circle(8, 8.75, 2.5))

        case .photoLibrary:
            stroke(box(1.5, 2.5, 13, 11))
            stroke(polyline([(1.5, 11), (5.5, 7.5), (8.5, 10), (10.5, 8.5), (14.5, 11.5)]), join: .round)

        case .delete:
            stroke(lines([(2, 4, 14, 4)]), join: .round)
            stroke(polyline([(6, 4), (6, 2.5), (10, 2.5), (10, 4)]), join: .round)
            stroke(polyline([(3.5, 4), (4.5, 14), (11.5, 14), (12.5, 4)]), join: .round)

        case .search:
            stroke(circle(6, 6, 5))
            stroke(lines([(9.5, 9.5, 13.5, 13.5)]))

        case .link:
            // Two overlapping chain links on the diagonal, drawn upright and turned about the centre.
            let diagonal = CGAffineTransform(translationX: 7, y: 7).rotated(by: .pi / 4).translatedBy(x: -7, y: -7)
            var links = Path(roundedRect: CGRect(x: 4.5, y: 0.5, width: 5, height: 7.5), cornerRadius: 2.5)
            links.addRoundedRect(in: CGRect(x: 4.5, y: 6, width: 5, height: 7.5), cornerSize: CGSize(width: 2.5, height: 2.5))
            stroke(links.applying(diagonal))

        case .circuit:
            // A ring with three stations on it, one exercise after another and round again.
            stroke(circle(7, 7, 5))
            for angle in [-90.0, 30.0, 150.0] {
                let radians = angle * .pi / 180
                let center = (7 + 5 * cos(radians), 7 + 5 * sin(radians))
                knockout(circle(center.0, center.1, 2))
                fill(circle(center.0, center.1, 1.5))
            }

        case .regenerate:
            var arc = Path()
            arc.addArc(center: CGPoint(x: 8, y: 8), radius: 6, startAngle: .degrees(0), endAngle: .degrees(306.1), clockwise: false)
            stroke(arc)
            stroke(polyline([(14, 1.5), (14, 5), (10.5, 5)]))

        case .back:
            stroke(polyline([(9, 1), (1, 9), (9, 17)]), SBStroke.emphasis)

        case .chevronLeft:
            stroke(polyline([(6, 1), (1, 6), (6, 11)]))

        case .chevronRight:
            stroke(polyline([(1, 1), (6, 6), (1, 11)]))

        case .chevronDown:
            stroke(polyline([(1, 1), (5, 5), (9, 1)]))

        case .send:
            stroke(lines([(0, 5, 13, 5)]), SBStroke.emphasis)
            stroke(polyline([(9, 1), (13, 5), (9, 9)]), SBStroke.emphasis)

        case .play:
            fill(polyline([(1, 1), (13, 8), (1, 15)], closed: true))
        }
    }

    // MARK: Path helpers (grid units)

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: SBRadius.box)
    }

    private func lines(_ segments: [(CGFloat, CGFloat, CGFloat, CGFloat)]) -> Path {
        var p = Path()
        for s in segments {
            p.move(to: CGPoint(x: s.0, y: s.1))
            p.addLine(to: CGPoint(x: s.2, y: s.3))
        }
        return p
    }

    private func polyline(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> Path {
        var p = Path()
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { p.closeSubpath() }
        return p
    }
}
