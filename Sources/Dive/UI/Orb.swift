import SwiftUI

/// Sthyra's living mark: a round dial standing out of the sheet, a black groove with a light in it, and a black cap with the
/// column emblem. The column's flutes are the sound bars. The voice overlay and the Home page draw this one.
struct Orb: View {
    enum Mood: Equatable { case calm, hearing, openMic, working, asking, stopped }
    var mood: Mood = .calm
    var size: CGFloat = 64
    /// The newest sound levels, 0 to 1. Empty draws the flutes at rest.
    var levels: [CGFloat] = []
    /// False draws one still moment: for pictures, Reduce Motion, and whenever nobody can see it.
    var moving = true
    /// Over the desktop there is no sheet to throw light on, only a shadow.
    var floats = false

    var body: some View {
        TimelineView(.animation(minimumInterval: mood == .calm ? 1 / 12 : 1 / 30, paused: !moving)) { clock in
            OrbFrame(mood: mood, size: size, levels: levels, floats: floats, time: moving ? clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) : 0)
                // Drawn by the graphics chip, with room for its shadow. That is half the work for the processor.
                .padding(size * 0.35).drawingGroup().padding(-size * 0.35)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The colours of a mood: the cap from its lit side to its far side, and the light in the groove.
/// Sthyra is black and ivory. Only what the owner must notice has a colour: an open microphone, and a question.
private struct Tint {
    let lit: Color, far: Color, light: Color
    init(_ mood: Orb.Mood) {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        (lit, far) = mood == .stopped ? (c(0.47, 0.45, 0.42), c(0.27, 0.26, 0.24)) : (c(0.24, 0.23, 0.21), c(0.03, 0.028, 0.025))
        switch mood {
        case .calm, .hearing, .working: light = .ivory
        case .openMic: light = c(0.49, 0.86, 0.62)
        case .asking: light = c(1, 0.68, 0.30)
        case .stopped: light = c(0.62, 0.60, 0.56)
        }
    }
}

/// One moment of the orb.
private struct OrbFrame: View {
    let mood: Orb.Mood, size: CGFloat, levels: [CGFloat], floats: Bool, time: Double

    private var loud: CGFloat { levels.suffix(3).max() ?? 0 }

    var body: some View {
        let tint = Tint(mood), cap = size * 0.69
        ZStack {
            Color.clear.raised(Circle(), floats ? .floating : .dial(size))
            groove(tint).frame(width: size * 0.87, height: size * 0.87)
            Circle()
                .fill(LinearGradient(colors: [tint.lit, tint.far], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .shadow(.inner(color: .white.opacity(0.30), radius: size * 0.016, x: size * 0.010, y: size * 0.010))
                    .shadow(.drop(color: .black.opacity(0.6), radius: size * 0.030, x: size * 0.018, y: size * 0.026)))
                .frame(width: cap, height: cap)
            glyph
        }
        .frame(width: size, height: size)
    }

    /// The black ring around the cap. Its light breathes at rest, swells with the voice, and runs round while it works.
    private func groove(_ tint: Tint) -> some View {
        let breath = 0.5 + 0.5 * sin(time * 1.3), bright = mood == .working ? 1 : 0.62 + 0.14 * breath + 0.24 * Double(loud)
        let light = mood == .working
            ? AnyShapeStyle(AngularGradient(colors: [tint.light.opacity(0.06), tint.light], center: .center, startAngle: .radians(time * 3.2), endAngle: .radians(time * 3.2 + 2 * .pi)))
            : AnyShapeStyle(tint.light)
        return Color.clear.carved(Circle(), .dial(size), fill: .groove)
            .overlay(Circle().strokeBorder(light, lineWidth: size * (0.020 + 0.034 * loud)).padding(size * 0.030).opacity(bright))
    }

    @ViewBuilder private var glyph: some View {
        switch mood {
        case .stopped:
            RoundedRectangle(cornerRadius: size * 0.05, style: .continuous).fill(Color.ivory).frame(width: size * 0.21, height: size * 0.21)
        case .asking:
            Text("?").font(.system(size: size * 0.40, weight: .bold, design: .rounded)).foregroundStyle(Color.ivory)
        default:
            Emblem(flutes: flutes, lit: lit, fine: size >= 100).frame(height: size * 0.45)
        }
    }

    /// The four flutes: the voice while it hears you, a small wave while it works, full height at rest.
    private var flutes: [CGFloat] {
        switch mood {
        case .hearing, .openMic:
            guard levels.count >= 5 else { return [1, 1, 1, 1] }
            // The newest level sits in the middle and runs out to both sides.
            let now = levels[levels.count - 1], before = levels[levels.count - 2] * 1.35
            return [before, now, now, before].map { 0.18 + 0.82 * min(1, $0) }
        case .working: return (0..<4).map { 0.70 + 0.30 * CGFloat(sin(time * 5 - Double($0) * 0.9)) }
        default: return [1, 1, 1, 1]
        }
    }

    /// The five signal points: all lit while the microphone stays open, one after the other while it works.
    private var lit: [Double] {
        switch mood {
        case .openMic: return Array(repeating: 1, count: 5)
        case .working: return (0..<5).map { max(0, cos(time * 4 - Double($0) * 1.25)) }
        default: return Array(repeating: 0, count: 5)
        }
    }
}
