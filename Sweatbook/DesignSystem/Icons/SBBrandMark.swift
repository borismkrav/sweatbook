import SwiftUI

/// The app-icon glyph (dumbbell, rising line, open ring) as stroke centerlines on a 100pt grid,
/// traced from the icon artwork.
///
/// Subpaths run in the order the icon's light sweep travels: out of the dumbbell handle, through the
/// plates, up the rising line, then counter-clockwise round the ring. Trimming the stroke therefore
/// lights the mark the same way the animated icon does.
struct SBBrandMarkShape: Shape {
    /// Stroke width on the 100pt grid.
    static let strokeWidth: CGFloat = 5.4

    private static let grid: CGFloat = 100
    private static let ringCenter = CGPoint(x: 53.4, y: 48.6)
    private static let ringRadius: CGFloat = 30.6

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func line(_ points: CGPoint...) { path.addLines(points) }

        // Dumbbell: handle stub, then the plates from the outside in.
        line(CGPoint(x: 11.3, y: 78.2), CGPoint(x: 15.75, y: 73.75))
        line(CGPoint(x: 10, y: 67.5), CGPoint(x: 21.5, y: 80))
        line(CGPoint(x: 11.75, y: 59.25), CGPoint(x: 29.75, y: 78))
        line(CGPoint(x: 14.75, y: 50.5), CGPoint(x: 38, y: 75.5))
        // Rising line.
        line(CGPoint(x: 30.6, y: 56.2), CGPoint(x: 43.75, y: 43.1), CGPoint(x: 53.1, y: 51.8), CGPoint(x: 85, y: 20.2))
        // Ring: the right arc from the bottom up, then the top arc to the left end.
        // `clockwise: true` reads as counter-clockwise on screen (SwiftUI's y axis points down).
        path.move(to: Self.point(at: 110.7))
        path.addArc(center: Self.ringCenter, radius: Self.ringRadius,
                    startAngle: .degrees(110.7), endAngle: .degrees(-24.4), clockwise: true)
        path.move(to: Self.point(at: -57.5))
        path.addArc(center: Self.ringCenter, radius: Self.ringRadius,
                    startAngle: .degrees(-57.5), endAngle: .degrees(-182), clockwise: true)

        let scale = min(rect.width, rect.height) / Self.grid
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale))
    }

    private static func point(at degrees: Double) -> CGPoint {
        let radians = degrees * .pi / 180
        return CGPoint(x: ringCenter.x + ringRadius * cos(radians), y: ringCenter.y + ringRadius * sin(radians))
    }
}

/// Coach's "working on it" indicator: light travelling through the brand mark, as in the animated
/// app icon — out of the dumbbell, up the rising line and round the ring, with a bright head and a
/// fading tail, then a short rest before the next pass. Under Reduce Motion the whole mark glows
/// and dims in place instead. Decorative; the text beside it carries the meaning.
struct SBThinkingMark: View {
    var size: CGFloat = SBSize.Icon.brandMark

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The loop starts here, so a pass always begins in the dumbbell when the mark appears.
    @State private var start = Date()

    /// One pass plus the rest after it, matching the app icon's loop.
    static let cycle: TimeInterval = 3.5
    /// Share of the cycle the light spends travelling; the rest is the pause.
    private static let travelShare: Double = 0.8
    /// Tail length as a fraction of the whole stroke.
    private static let tail: CGFloat = 0.35
    /// Tail drawn as stacked segments, each shorter and brighter towards the head, so it fades out.
    private static let tailSteps = 5
    /// How much the unlit mark is dimmed so the light stands out against it.
    private static let restingOpacity: Double = 0.55

    var body: some View {
        TimelineView(.animation) { timeline in
            let phase = Self.phase(of: timeline.date.timeIntervalSince(start))
            ZStack {
                SBBrandMarkShape().stroke(SBColor.accent, style: style).opacity(Self.restingOpacity)
                if reduceMotion {
                    SBBrandMarkShape().stroke(SBColor.accent, style: style)
                        .shadow(color: SBColor.accent, radius: size / 10)
                        .opacity(Self.glow(phase))
                } else {
                    light(head: Self.head(phase))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// The lit part of the stroke: a cream head trailing into tobacco, with a glow around it only.
    private func light(head: CGFloat) -> some View {
        ZStack {
            // Longest (faintest) first, so each shorter, brighter step lands on top and the head last.
            ForEach((1...Self.tailSteps).reversed(), id: \.self) { step in
                let fraction = CGFloat(step) / CGFloat(Self.tailSteps)
                SBBrandMarkShape()
                    .trim(from: max(0, head - Self.tail * fraction), to: min(1, max(0, head)))
                    .stroke(step == 1 ? SBColor.text : SBColor.accent, style: style)
                    .opacity(step == 1 ? 1 : 1.1 - Double(fraction))
            }
        }
        .shadow(color: SBColor.accent, radius: size / 10)
    }

    private var style: StrokeStyle {
        StrokeStyle(lineWidth: SBBrandMarkShape.strokeWidth * size / 100, lineCap: .butt, lineJoin: .miter)
    }

    /// Where the head is along the stroke (0…1 plus the tail, so the tail leaves the ring too).
    /// Eased in and out so the light gathers in the dumbbell and settles on the ring.
    private static func head(_ phase: Double) -> CGFloat {
        let travel = min(1, phase / travelShare)
        let eased = travel * travel * (3 - 2 * travel)
        return CGFloat(eased) * (1 + tail)
    }

    /// Reduce Motion: 0 → 1 → 0 over a cycle, eased.
    private static func glow(_ phase: Double) -> Double {
        (1 - cos(phase * 2 * .pi)) / 2
    }

    /// How far through the current cycle (0…1) the loop is.
    private static func phase(of elapsed: TimeInterval) -> Double {
        elapsed.truncatingRemainder(dividingBy: cycle) / cycle
    }
}

#Preview("Thinking mark") {
    VStack(spacing: SBSpace.s24) {
        SBThinkingMark()
        SBThinkingMark(size: SBSize.Circle.avatarLarge)
    }
    .padding(SBSpace.s24)
    .background(SBColor.bg)
}
