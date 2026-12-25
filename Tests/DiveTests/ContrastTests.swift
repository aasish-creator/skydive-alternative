import AppKit
import SwiftUI
import Testing
@testable import Dive

/// Words must read on every piece they stand on, by day and by night: 4.5 to 1 or better.
struct ContrastTests {
    private static let pairs: [(name: String, words: Color, under: Color)] = [
        ("ink on the sheet", .ink, .surface), ("quiet on the sheet", .quiet, .surface), ("dive on the sheet", .dive, .surface),
        ("good on the sheet", .good, .surface), ("warn on the sheet", .warn, .surface),
        ("words on the main button", .onDive, .dive), ("words on the end button", .white, .halt), ("words on an answer", .ivory, .answer),
    ]

    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
    func wordsReadOnTheirGround(_ name: NSAppearance.Name) throws {
        let look = try #require(NSAppearance(named: name))
        for pair in Self.pairs {
            let ratio = Self.ratio(Self.light(pair.words, look), Self.light(pair.under, look))
            #expect(ratio >= 4.5, "\(pair.name), \(name.rawValue): \(ratio)")
        }
    }

    private static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    /// Relative luminance, as WCAG defines it.
    private static func light(_ color: Color, _ look: NSAppearance) -> Double {
        var parts = [0.0, 0.0, 0.0]
        look.performAsCurrentDrawingAppearance {
            if let c = NSColor(color).usingColorSpace(.sRGB) { parts = [c.redComponent, c.greenComponent, c.blueComponent].map(Double.init) }
        }
        let line = parts.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * line[0] + 0.7152 * line[1] + 0.0722 * line[2]
    }
}
