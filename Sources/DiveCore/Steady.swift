import CoreGraphics
import Foundation

public extension Target {
    /// The label with every number as one sign, so 9:59 and 10:00 look alike.
    internal var shape: String {
        var out = "", inNumber = false
        for c in label {
            if c.isNumber { if !inNumber { out.append("#") }; inNumber = true } else { out.append(c); inNumber = false }
        }
        return out
    }

    /// Whether two reads show the same screen. A song's time, a download or a counter goes on for ever, so numbers that only count do not
    /// keep a screen from being still. `whole` is false when macOS was too slow to give the full list: then the part both have must agree.
    /// `counts` is false where only a clock may differ, since the other numbers can be what a step was meant to change.
    static func still(_ a: [Target], _ b: [Target], whole: Bool = true, counts: Bool = true) -> Bool {
        let few = min(a.count, b.count), many = max(a.count, b.count)
        guard whole ? few == many : few * 10 >= many * 6 else { return false }
        return zip(a, b).allSatisfy { $0 == $1 || ticks($0, $1, counts: counts) }
    }

    /// The same control with another number in it. A longer number may make it a little wider.
    private static func ticks(_ a: Target, _ b: Target, counts: Bool) -> Bool {
        let play: CGFloat = 12
        guard a.role == b.role, a.checked == b.checked, a.label != b.label, counts || a.label.contains(":"), a.shape == b.shape else { return false }
        return abs(a.rect.minX - b.rect.minX) <= play && abs(a.rect.maxX - b.rect.maxX) <= play
            && abs(a.rect.minY - b.rect.minY) <= play && abs(a.rect.maxY - b.rect.maxY) <= play
    }
}

/// Whether a picture still tells the truth about some places after more steps. One picture can then serve many clicks and strokes,
/// where each used to cost a new picture and another wait for the AI.
public enum Steady {
    /// New controls this close together are one thing, such as the rows of a menu. A click between two rows lands in the menu too.
    static let near: CGFloat = 36

    private struct Spot: Hashable {
        let role, name: String, x, y, w, h: Int
        init(_ t: Target) {
            role = t.role
            // Only a clock or a percentage may run. "Invoice 12" in the place of "Invoice 13" is another row.
            name = t.label.allSatisfy { $0.isNumber || " :%.,/-−".contains($0) } ? t.shape : t.label
            x = Int(t.rect.minX.rounded()); y = Int(t.rect.minY.rounded()); w = Int(t.rect.width.rounded()); h = Int(t.rect.height.rounded())
        }
    }

    /// `before` is the list from the moment of the picture. On and off and a running clock do not count.
    /// `whole` is false when a busy Mac cut one of the lists short. Such a list says nothing about the rest, so most of it must be there,
    /// and whatever the first list did not hold counts as new.
    public static func holds(_ places: [CGPoint], before: [Target], now: [Target], whole: Bool = true) -> Bool {
        guard whole || (!before.isEmpty && now.count * 10 >= before.count * 9) else { return false }
        let old = Set(before.map(Spot.init)), new = Set(now.map(Spot.init))
        let gone = (whole ? before : Array(before.prefix(now.count))).filter { !new.contains(Spot($0)) }, came = now.filter { !old.contains(Spot($0)) }
        // More than one in five moved or went: another page, or it scrolled.
        guard gone.count * 5 <= before.count else { return false }
        let blocked = gone.map(\.rect) + groups(came.map(\.rect))
        return places.allSatisfy { p in !blocked.contains { $0.contains(p) } }
    }

    /// Rectangles that lie close together, joined into the area they cover.
    static func groups(_ all: [CGRect]) -> [CGRect] {
        all.reduce(into: [CGRect]()) { joined, next in
            var area = next
            while let i = joined.firstIndex(where: { $0.insetBy(dx: -near, dy: -near).intersects(area) }) { area = area.union(joined.remove(at: i)) }
            joined.append(area)
        }
    }
}

/// The places the pointer goes through in one stroke: short moves, so an app that draws gets a line and not a few dots.
public enum Stroke {
    static let step: CGFloat = 8, most = 500
    /// Anything smaller than this, in points, moves and draws nothing worth having, and a program may take it for a click.
    static let small: CGFloat = 24

    /// Whether a program can take this stroke for a click. `onOne`: down and up are on the same thing that can be pressed.
    /// `named`: there is a control or there are words where it ends, so there and back can be a click too, and not only a circle someone draws.
    /// A wide button that an app draws itself, with no name and no press action, cannot be told from a canvas.
    public static func isClick(_ places: [CGPoint], onOne: Bool, named: Bool = false) -> Bool {
        let xs = places.map(\.x), ys = places.map(\.y)
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max(), let from = places.first, let to = places.last else { return true }
        return onOne || max(right - left, bottom - top) < small || (named && hypot(to.x - from.x, to.y - from.y) < small)
    }

    /// Without the first place, where the button goes down.
    public static func path(_ places: [CGPoint]) -> [CGPoint] {
        let legs = Array(zip(places, places.dropFirst()))
        let length = legs.reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        // A very long stroke takes longer moves, not more of them.
        let move = max(step, length / CGFloat(most))
        return legs.flatMap { a, b -> [CGPoint] in
            let n = max(1, Int((hypot(b.x - a.x, b.y - a.y) / move).rounded(.up)))
            return (1...n).map { i in let t = CGFloat(i) / CGFloat(n); return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        }
    }
}
