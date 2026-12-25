import AppKit
import SwiftUI

/// Sthyra's emblem: a fluted column under a scrolled capital, with five signal points running out of it.
/// Numbers are measured from the studio's logo, in its own points, so every size draws the same shape.
enum Mark {
    static let bounds = CGRect(x: 9.7, y: 36.8, width: 234.5, height: 286.8)
    static let middle: CGFloat = 126.95
    /// Line widths of the capital and of the column.
    static let heavy: CGFloat = 8.35, line: CGFloat = 6.9
    static let fluteTop: CGFloat = 112.2
    /// The five signal points, three on the left and two on the right, and how large their ring is.
    static let points: [CGPoint] = [CGPoint(x: 41.9, y: 165), CGPoint(x: 41.9, y: 205.7), CGPoint(x: 41.9, y: 248.1), CGPoint(x: 211.5, y: 184), CGPoint(x: 211.5, y: 225.4)]
    static let ring: CGFloat = 10.6

    /// The lower edge of the column, which ends in a point like a pencil.
    static func foot(_ x: CGFloat) -> CGFloat { 318.6 - 0.667 * abs(x - middle) }

    static let slab = CGRect(x: 44.3, y: 41.05, width: 165.3, height: 17.05)

    /// The capital's line: out to both sides and round into the two scrolls.
    static let scrolls: Path = {
        var left = Path()
        left.move(to: CGPoint(x: middle, y: 58.1))
        left.addLine(to: CGPoint(x: 41.3, y: 58.1))
        // Quarter turns, each a little smaller: left, bottom, right, top, left again, and the curl.
        let turns: [(CGPoint, Bool)] = [(CGPoint(x: 13.85, y: 87.35), true), (CGPoint(x: 41.3, y: 116.6), false), (CGPoint(x: 64.2, y: 92), true),
                                        (CGPoint(x: 47, y: 74.6), false), (CGPoint(x: 32.3, y: 88), true), (CGPoint(x: 40, y: 98.5), false)]
        for (end, sideways) in turns { quarter(&left, to: end, sideways: sideways) }
        left.addQuadCurve(to: CGPoint(x: 49.6, y: 93.4), control: CGPoint(x: 45.5, y: 98.5))
        var both = left
        both.addPath(left, transform: CGAffineTransform(translationX: 2 * middle, y: 0).scaledBy(x: -1, y: 1))
        return both
    }()

    /// A quarter of an ellipse from where the path is. `sideways`: it starts out horizontal and arrives upright.
    private static func quarter(_ p: inout Path, to end: CGPoint, sideways: Bool) {
        guard let from = p.currentPoint else { return }
        let k: CGFloat = 0.5523, dx = (end.x - from.x) * k, dy = (end.y - from.y) * k
        p.addCurve(to: end, control1: CGPoint(x: from.x + (sideways ? dx : 0), y: from.y + (sideways ? 0 : dy)),
                   control2: CGPoint(x: end.x - (sideways ? 0 : dx), y: end.y - (sideways ? dy : 0)))
    }

    static let shaft: Path = {
        let left: CGFloat = 78.85, right = 2 * middle - left, top: CGFloat = 98.9
        return Path { p in
            p.addLines([CGPoint(x: left, y: top), CGPoint(x: right, y: top), CGPoint(x: right, y: foot(right)), CGPoint(x: middle, y: foot(middle)), CGPoint(x: left, y: foot(left))])
            p.closeSubpath()
        }
    }()

    static let flutes: [CGFloat] = [99.2, 118, 136.05, 154.7]

    /// The line from the column's outer flute to a signal point.
    static func wire(_ n: Int) -> Path {
        let end = points[n], left = end.x < middle
        return Path { p in
            p.move(to: CGPoint(x: left ? flutes[0] : flutes[3], y: end.y + 0.5))
            p.addLine(to: CGPoint(x: end.x + (left ? ring : -ring), y: end.y + 0.5))
        }
    }

    /// What the menu bar picture shows.
    enum State { case idle, listening, handsFree, working }

    /// The menu bar picture: a template image, so macOS colours it for a light or dark bar. At this size the emblem is its
    /// capital and three flutes. The flutes light up while Sthyra hears you, the signal points join in hands-free, and three
    /// dots stand in the column's place while it works.
    static func menuBar(_ state: State, label: String) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setFill(); NSColor.black.setStroke()
            NSBezierPath(roundedRect: CGRect(x: 3.2, y: 1, width: 11.6, height: 1.6), xRadius: 0.4, yRadius: 0.4).fill()
            let scrolls = NSBezierPath()
            scrolls.lineWidth = 1.3
            for side in [-1.0, 1.0] as [CGFloat] { scrolls.appendOval(in: CGRect(x: 9 + side * 5.5 - 1.7, y: 4.4, width: 3.4, height: 3.4)) }
            scrolls.move(to: CGPoint(x: 3.5, y: 4.4)); scrolls.line(to: CGPoint(x: 14.5, y: 4.4))
            scrolls.stroke()
            if state == .working {
                for x in [5.2, 9, 12.8] as [CGFloat] { NSBezierPath(ovalIn: CGRect(x: x - 1.25, y: 11.2, width: 2.5, height: 2.5)).fill() }
                return true
            }
            if state == .handsFree { for x in [2, 16] as [CGFloat] { NSBezierPath(ovalIn: CGRect(x: x - 1.15, y: 11.2, width: 2.3, height: 2.3)).fill() } }
            NSColor.black.withAlphaComponent(state == .idle ? 0.55 : 1).setFill()
            for (x, foot) in [(6.3, 15.4), (9, 17.2), (11.7, 15.4)] as [(CGFloat, CGFloat)] {
                NSBezierPath(roundedRect: CGRect(x: x - 0.8, y: 7.2, width: 1.6, height: foot - 7.2), xRadius: 0.5, yRadius: 0.5).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = label
        return image
    }
}

/// The emblem in ivory, with parts that can move.
struct Emblem: View {
    /// How much of each of the four flutes shows, 0 to 1. The voice moves them.
    var flutes: [CGFloat] = [1, 1, 1, 1]
    /// How brightly each of the five signal points is lit, 0 to 1.
    var lit: [Double] = [0, 0, 0, 0, 0]
    /// The logo's own lines. Small sizes draw fewer and heavier ones.
    var fine = true

    var body: some View {
        Canvas { ctx, size in
            let b = Mark.bounds, s = min(size.width / b.width, size.height / b.height)
            ctx.translateBy(x: size.width / 2 - b.midX * s, y: size.height / 2 - b.midY * s)
            ctx.scaleBy(x: s, y: s)
            if fine { drawFine(ctx) } else { drawBold(ctx) }
        }
        .aspectRatio(Mark.bounds.size, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func drawFine(_ ctx: GraphicsContext) {
        let ivory = GraphicsContext.Shading.color(.ivory)
        ctx.stroke(Path(Mark.slab), with: ivory, style: StrokeStyle(lineWidth: Mark.heavy, lineJoin: .miter))
        ctx.stroke(Mark.scrolls, with: ivory, style: StrokeStyle(lineWidth: 7.7, lineJoin: .round))
        ctx.stroke(Path { $0.move(to: CGPoint(x: 62, y: 81)); $0.addLine(to: CGPoint(x: 2 * Mark.middle - 62, y: 81)) }, with: ivory, lineWidth: Mark.heavy)
        ctx.stroke(Mark.shaft, with: ivory, style: StrokeStyle(lineWidth: 7.4, lineJoin: .miter))
        for (n, x) in Mark.flutes.enumerated() { flute(ctx, x: x, top: Mark.fluteTop, width: Mark.line, share: flutes[n]) }
        for (n, p) in Mark.points.enumerated() {
            let ring = CGRect(x: p.x - Mark.ring, y: p.y - Mark.ring, width: 2 * Mark.ring, height: 2 * Mark.ring)
            ctx.stroke(Mark.wire(n), with: ivory, lineWidth: Mark.line)
            ctx.fill(Path(ellipseIn: ring), with: .color(.ivory.opacity(lit[n])))
            ctx.stroke(Path(ellipseIn: ring), with: ivory, lineWidth: 7.4)
        }
    }

    private func drawBold(_ ctx: GraphicsContext) {
        let ivory = GraphicsContext.Shading.color(.ivory), m = Mark.middle
        ctx.stroke(Path { $0.move(to: CGPoint(x: 43, y: 46)); $0.addLine(to: CGPoint(x: 2 * m - 43, y: 46)) }, with: ivory, lineWidth: 18)
        ctx.stroke(Path { $0.move(to: CGPoint(x: 41, y: 73)); $0.addLine(to: CGPoint(x: 2 * m - 41, y: 73)) }, with: ivory, lineWidth: 14)
        for x in [41, 2 * m - 41] { ctx.stroke(Path(ellipseIn: CGRect(x: x - 20, y: 73, width: 40, height: 40)), with: ivory, lineWidth: 14) }
        for (n, x) in [m - 39, m - 13, m + 13, m + 39].enumerated() { flute(ctx, x: x, top: 104, width: 14, share: flutes[n]) }
        for (n, p) in Mark.points.enumerated() {
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 13, y: p.y - 13, width: 26, height: 26)), with: .color(.ivory.opacity(0.5 + 0.5 * lit[n])))
        }
    }

    /// One flute. It stands on the foot of the column and is lit as high as the voice carries it. The rest stays faint, so the
    /// column is always whole.
    private func flute(_ ctx: GraphicsContext, x: CGFloat, top: CGFloat, width: CGFloat, share: CGFloat) {
        let foot = Mark.foot(x), high = max(width, (foot - top) * share)
        func bar(_ height: CGFloat) -> Path { Path(CGRect(x: x - width / 2, y: foot - height, width: width, height: height)) }
        if share < 1 { ctx.fill(bar(foot - top), with: .color(.ivory.opacity(0.3))) }
        ctx.fill(bar(high), with: .color(.ivory))
    }
}

/// The app icon, drawn as shapes so it is sharp at any size: the emblem standing out of a black tile.
/// Support/Sthyra.icns is this view: `Sthyra --render-ui --only=icon` draws it at 1024 points of its own square, and once
/// more with the bold emblem for the smallest sizes.
struct AppMark: View {
    var size: CGFloat = 52
    var fine = true
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(red: 0.165, green: 0.157, blue: 0.145), Color(red: 0.027, green: 0.025, blue: 0.022)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .shadow(.inner(color: .white.opacity(0.16), radius: size * 0.012, x: size * 0.006, y: size * 0.008))
                .shadow(.drop(color: .black.opacity(0.34), radius: size * 0.02, x: size * 0.006, y: size * 0.012)))
            shape.strokeBorder(LinearGradient(colors: [.ivory.opacity(0.42), .ivory.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(0.5, size * 0.007))
            Emblem(fine: fine)
                .frame(height: size * (fine ? 0.62 : 0.66))
                .shadow(color: .black.opacity(0.75), radius: size * 0.014, x: size * 0.010, y: size * 0.014)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
