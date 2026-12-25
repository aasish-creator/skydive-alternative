import AppKit
import SwiftUI

// Every Sthyra screen is one sheet of a single colour. Pieces stand out of it or are carved into it, and the light always
// comes from the top left: a raised piece throws its shadow down and to the right, a carved one is dark along its upper left.
// Raised means it can be pressed or it holds things. Carved means something sits in it: words, a symbol, the chosen one.

/// A colour with a light and a dark value.
private func pair(_ name: String, light: (Double, Double, Double, Double), dark: (Double, Double, Double, Double)) -> Color {
    func colour(_ c: (Double, Double, Double, Double)) -> NSColor { NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3) }
    let day = colour(light), night = colour(dark)
    return Color(nsColor: NSColor(name: name) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day })
}

// Sthyra's own two colours are black and a warm ivory. By day the sheet is ivory and the accent is black, by night the other
// way round. Only what carries a warning, an all-clear or an ending has a hue.
extension Color {
    /// The sheet everything is made of: warm ivory by day, near black by night.
    static let surface = pair("surface", light: (0.914, 0.898, 0.867, 1), dark: (0.086, 0.082, 0.075, 1))
    /// The shadow and the light a piece throws on the sheet.
    static let shade = pair("shade", light: (0.47, 0.42, 0.34, 0.50), dark: (0, 0, 0, 0.80))
    static let glow = pair("glow", light: (1, 1, 1, 0.90), dark: (0.52, 0.48, 0.41, 0.24))
    /// The two ends of a rounded face, and the lit rim on its upper left.
    static let faceLight = pair("faceLight", light: (1, 1, 1, 0.42), dark: (1, 1, 1, 0.060))
    static let faceDark = pair("faceDark", light: (0.36, 0.30, 0.21, 0.09), dark: (0, 0, 0, 0.18))
    static let rim = pair("rim", light: (1, 1, 1, 0.80), dark: (1, 0.97, 0.91, 0.14))
    /// The fine line around a carved piece, so its edge shows on any screen.
    static let brim = pair("brim", light: (0.35, 0.30, 0.22, 0.24), dark: (0.85, 0.80, 0.71, 0.17))
    /// The cap of a switch that is off.
    static let knob = pair("knob", light: (0.980, 0.973, 0.957, 1), dark: (0.66, 0.64, 0.60, 1))

    /// Words, and the smaller words. Both read on the sheet at 4.5 to 1 or better.
    static let ink = pair("ink", light: (0.071, 0.067, 0.059, 1), dark: (0.949, 0.937, 0.914, 1))
    static let quiet = pair("quiet", light: (0.353, 0.329, 0.290, 1), dark: (0.690, 0.667, 0.624, 1))
    /// The accent, black by day and ivory by night, and the words on it.
    static let dive = pair("dive", light: (0.055, 0.051, 0.045, 1), dark: (0.949, 0.937, 0.914, 1))
    static let onDive = pair("onDive", light: (0.965, 0.953, 0.929, 1), dark: (0.071, 0.067, 0.059, 1))
    /// Fine, needs the owner, and the button that ends something.
    static let good = pair("good", light: (0.039, 0.413, 0.233, 1), dark: (0.448, 0.841, 0.598, 1))
    static let warn = pair("warn", light: (0.574, 0.291, 0.011, 1), dark: (0.964, 0.714, 0.411, 1))
    static let halt = pair("halt", light: (0.675, 0.102, 0.109, 1), dark: (0.760, 0.180, 0.170, 1))
    /// The black bubble for Sthyra's own answers.
    static let answer = pair("answer", light: (0.055, 0.051, 0.045, 1), dark: (0.024, 0.022, 0.019, 1))
    /// The emblem's ivory and the black it stands on. Both are the same by day and by night.
    static let ivory = Color(red: 0.949, green: 0.937, blue: 0.914)
    static let groove = Color(red: 0.035, green: 0.032, blue: 0.028)
}

/// How far a piece stands out of the sheet, or how deep it is carved. A floating one hangs over the desktop, and a
/// dial's relief grows with its width.
enum Depth: Equatable {
    case panel, control, small, floating, dial(CGFloat)
    fileprivate var offset: CGFloat {
        switch self { case .panel, .floating: 6; case .control: 3; case .small: 1.5; case .dial(let width): width * 0.035 }
    }
    fileprivate var blur: CGFloat {
        switch self { case .panel: 9; case .control: 4; case .small: 2; case .floating: 12; case .dial(let width): width * 0.052 }
    }
    /// Only the sheet can catch light. Over someone's desktop a white shadow would be a stain.
    fileprivate var lights: Bool { self != .floating }
    /// A large piece has a flat face, a smaller one a rounded face.
    fileprivate var flat: Bool { switch self { case .panel, .dial: true; case .control, .small, .floating: false } }
}

/// Raises a shape out of the sheet behind a view, or carves it in.
private struct Relief<S: InsettableShape>: ViewModifier {
    let shape: S, depth: Depth, carved: Bool, fill: Color
    @Environment(\.colorSchemeContrast) private var contrast
    /// Light on a coloured piece is fainter, or it washes out the words on it.
    private var light: Double { fill == .surface || fill == .knob ? 1 : 0.35 }

    func body(content: Content) -> some View {
        content
            .background { if carved { well } else { hill } }
            .overlay { if contrast == .increased { shape.strokeBorder(Color.ink, lineWidth: 1) } }
    }

    private var hill: some View {
        let o = depth.offset, b = depth.blur
        return shape
            .fill(fill.shadow(.drop(color: depth.lights ? .shade : .black.opacity(0.34), radius: b, x: o, y: o)).shadow(.drop(color: depth.lights ? .glow : .clear, radius: b, x: -o, y: -o)))
            .overlay { if !depth.flat { shape.fill(LinearGradient(colors: [.faceLight, .clear, .faceDark], startPoint: .topLeading, endPoint: .bottomTrailing)).opacity(light) } }
            .overlay(shape.strokeBorder(LinearGradient(colors: [.rim, .rim.opacity(0)], startPoint: .topLeading, endPoint: .center), lineWidth: 1).opacity(light))
    }

    private var well: some View {
        let o = depth.offset * 0.7, b = depth.blur * 0.8
        return shape
            .fill(fill.shadow(.inner(color: .shade, radius: b, x: o, y: o)).shadow(.inner(color: .glow.opacity(light), radius: b, x: -o, y: -o)))
            .overlay(shape.strokeBorder(Color.brim, lineWidth: 1))
    }
}

private struct SunkKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True while the button around a panel is held down.
    var sunk: Bool { get { self[SunkKey.self] } set { self[SunkKey.self] = newValue } }
}

/// A panel that sinks while its button is held, and stays carved in when it is the chosen one.
private struct Panel: ViewModifier {
    let radius: CGFloat, chosen: Bool
    @Environment(\.sunk) private var sunk

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .modifier(Relief(shape: shape, depth: sunk || chosen ? .control : .panel, carved: sunk || chosen, fill: .surface))
            .overlay { if chosen { shape.strokeBorder(Color.dive, lineWidth: 2) } }
    }
}

extension View {
    func raised<S: InsettableShape>(_ shape: S, _ depth: Depth = .control, fill: Color = .surface) -> some View {
        modifier(Relief(shape: shape, depth: depth, carved: false, fill: fill))
    }
    func carved<S: InsettableShape>(_ shape: S, _ depth: Depth = .control, fill: Color = .surface) -> some View {
        modifier(Relief(shape: shape, depth: depth, carved: true, fill: fill))
    }
    func panel(_ radius: CGFloat = Space.card, chosen: Bool = false) -> some View { modifier(Panel(radius: radius, chosen: chosen)) }
}

/// A line engraved in the sheet: a dark edge and a lit one.
struct Groove: View {
    var vertical = false
    var body: some View {
        let layout = vertical ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            Color.shade.frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            Color.glow.frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
        }
        .accessibilityHidden(true)
    }
}

/// A small light in a socket, next to the words that say what it means.
struct Lamp: View {
    let color: Color
    var body: some View {
        Circle().fill(color.shadow(.drop(color: color.opacity(0.55), radius: 2.5))).frame(width: 6, height: 6)
            .padding(2.5).carved(Circle(), .small)
            .accessibilityHidden(true)
    }
}
