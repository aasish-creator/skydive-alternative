import Foundation

/// Compares names by how they sound, so an app still opens when the speech model wrote other words:
/// "father shop" for Photoshop, "system sightings" for System Settings, or ఫోటోషాప్ in Telugu letters.
public enum SoundAlike {
    /// Two names below this score only share some sounds.
    static let enough = 0.745
    /// The best name has to be this much better than the next one. Otherwise the AI decides.
    static let margin = 0.06

    private static let digits = ["0": "siro", "1": "van", "2": "tu", "3": "tri", "4": "for", "5": "faiv", "6": "siks", "7": "seven", "8": "eit", "9": "nain"]
    /// English spelling to sounds, in this order. S is "sh" and C is "ch".
    private static let spelling: [(String, String)] = [
        ("chr", "kr"), ("tch", "C"), ("sch", "sk"), ("tion", "San"), ("sion", "San"), ("ight", "ait"), ("ph", "f"), ("sh", "S"), ("ch", "C"), ("gh", "g"),
        ("ck", "k"), ("wh", "v"), ("th", "t"), ("dh", "d"), ("bh", "b"), ("kh", "k"), ("dg", "j"), ("x", "ks"), ("qu", "kv"), ("q", "k"),
        ("ce", "se"), ("ci", "si"), ("cy", "si"), ("c", "k"), ("w", "v"), ("z", "s"), ("ee", "i"), ("oo", "u"), ("ou", "au"), ("y", "i"),
    ]
    private static let vowels = Set("aeiou")
    private static let groups: [Set<Character>] = [["b", "p"], ["d", "t"], ["g", "k"], ["s", "S", "C", "j"], ["v", "f"], ["m", "n"], ["l", "r"]]

    /// The sounds of a name as one word, since speech often splits it in other places: "whats app", "in design".
    public static func sounds(_ name: String) -> [Character] {
        var s = name
        if s.unicodeScalars.contains(where: { !$0.isASCII }) {
            // ICU writes Telugu చ as c, and ఫ as ph.
            let latin = s.applyingTransform(.toLatin, reverse: false) ?? s
            s = s.unicodeScalars.contains { (0x0900...0x0DFF).contains($0.value) } ? latin.replacingOccurrences(of: "c", with: "ch") : latin
            for (from, to) in [("ś", "sh"), ("ṣ", "sh")] { s = s.replacingOccurrences(of: from, with: to) }
        }
        s = s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        var out: [Character] = []
        for word in s.split(whereSeparator: { !$0.isASCII || !($0.isLetter || $0.isNumber) }) {
            var w = word.map { digits[String($0)] ?? String($0) }.joined()
            // The e at the end of "Chrome" is silent.
            if w.count > 3, w.hasSuffix("e"), let before = w.dropLast().last, !vowels.contains(before) { w.removeLast() }
            for (from, to) in spelling { w = w.replacingOccurrences(of: from, with: to) }
            for c in w where out.last != c { out.append(c) }
        }
        return out
    }

    private static func swap(_ a: Character, _ b: Character) -> Double {
        if a == b { return 0 }
        if vowels.contains(a), vowels.contains(b) { return 0.3 }
        return groups.contains { $0.contains(a) && $0.contains(b) } ? 0.4 : 1
    }
    private static func skip(_ c: Character) -> Double { vowels.contains(c) ? 0.4 : c == "h" || c == "r" ? 0.5 : 1 }

    /// 1 for the same sounds, 0 for nothing alike.
    static func score(_ a: [Character], _ b: [Character]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = [0.0]
        for c in b { row.append(row.last! + skip(c)) }
        for x in a {
            var next = [row[0] + skip(x)]
            for (j, y) in b.enumerated() { next.append(min(row[j] + swap(x, y), row[j + 1] + skip(x), next[j] + skip(y))) }
            row = next
        }
        // Another first sound is rarely the same name: "mail" is not "tail".
        let start = swap(a[0], b[0]) == 1 ? 0.5 : 0
        return max(0, 1 - (row.last! + start) / Double(max(a.count, b.count)))
    }

    /// The one thing among `names` that sounds like what was said, or nil when none or several do.
    public static func best<T: Hashable>(_ spoken: String, among names: [(sounds: [Character], value: T)]) -> T? {
        let said = sounds(spoken)
        // "Open my email" can mean a web page as well, so the AI decides.
        guard said.count >= 4, !spoken.lowercased().split(whereSeparator: { !$0.isLetter }).contains(where: { ["email", "emails", "gmail"].contains($0) }) else { return nil }
        var top: [T: Double] = [:]
        for n in names where n.sounds.count >= 4 { top[n.value] = max(top[n.value] ?? 0, score(said, n.sounds)) }
        let order = top.sorted { $0.value > $1.value }
        guard let first = order.first, first.value >= enough, order.count < 2 || first.value - order[1].value >= margin else { return nil }
        return first.key
    }
}
