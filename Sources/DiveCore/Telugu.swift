import Foundation

/// Telugu puts the verb last, and everyday Telugu borrows the English one: "Photoshop open cheyyi", "scroll down cheyyi",
/// "volume penchu". This turns such short commands into the English form the built-in commands know, in Telugu or English letters.
/// Anything longer or unsure stays as it was said, for the AI.
public enum Telugu {
    /// "Do it", in the ways it is written. Spelled by `plain`.
    private static let dos: Set<String> = ["cey", "ceyi", "ceyu", "ceyandi", "cesey", "ceseyi", "ceseyandi", "ceyava", "ceyara", "ceyra", "ceyagalava", "cedam"]
    private static let opens: Set<String> = ["teruvu", "teru", "teravandi", "teruvandi", "terici", "teravu"]
    /// "Notes ki vellu": go to Notes.
    private static let goes: Set<String> = ["velu", "velandi", "po", "podam"]
    private static let around: Set<String> = ["please", "plis", "plij", "koncem", "dayacesi", "okasari", "oksari", "na", "naku", "ipudu", "anna", "ra", "app", "yap", "ap"]
    /// Endings that stand on their own: "Photoshop ni open cheyyi".
    private static let marks: Set<String> = ["ni", "nu", "ki", "ku", "loki"]
    /// A name with one of these in it is more than a name.
    private static let verbs: Set<String> = ["cesi", "cesina", "cesaka", "open", "teruvu", "terici", "mariyu", "taruvata", "tarvata", "lo", "nunci", "kosam"]
    /// Commands said with "cheyyi", and what the built-in commands call them.
    private static let commands: [(said: Set<String>, means: String)] = [
        (["scroll down", "down scroll", "kindaki scroll", "kindiki scroll", "kinda scroll"], "scroll down"),
        (["scroll up", "up scroll", "paiki scroll", "paina scroll"], "scroll up"),
        (["copy"], "copy"), (["paste"], "paste"), (["undo"], "undo"), (["redo"], "redo"), (["select all", "anni select", "anta select"], "select all"),
        (["pause", "music pause", "song pause", "video pause"], "pause"), (["resume", "music resume", "song resume"], "resume"),
        (["zoom in"], "zoom in"), (["zoom out"], "zoom out"),
        (["window close", "close window", "ee window close", "i window close"], "close the window"),
        (["tab close", "close tab", "ee tab close", "i tab close"], "close the tab"),
        (["new tab open", "kotta tab open", "open new tab"], "new tab"), (["new window open", "kotta window open"], "new window"),
    ].map { (Set($0.0.map(squeeze)), $0.1) }
    private static func squeeze(_ line: String) -> String { line.split(separator: " ").map { plain(String($0)) }.joined(separator: " ") }
    private static let louder: Set<String> = ["pencu", "pencandi", "ekuva"], quieter: Set<String> = ["tagincu", "tagincandi", "takuva"]
    private static let sounds: Set<String> = ["volume", "valyum", "volyum", "valum", "sound", "saund"]

    /// A word in simple Latin letters: చెయ్యి, cheyyi and cheyi are all "ceyi".
    static func plain(_ word: String) -> String {
        let telugu = word.unicodeScalars.contains { (0x0C00...0x0C7F).contains($0.value) }
        var s = telugu ? word.applyingTransform(.toLatin, reverse: false) ?? word : word
        s = s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased().replacingOccurrences(of: "\u{200C}", with: "")
        if !telugu, s.hasPrefix("ch") || s.contains("nch") || s.contains("ich") { s = s.replacingOccurrences(of: "ch", with: "c") }
        // "kontha", "tharuvatha": the h only marks a soft t.
        if !telugu, s != "the" { s = s.replacingOccurrences(of: "th", with: "t") }
        var out = ""
        for c in s where out.last != c { out.append(c) }
        return out
    }

    /// Usual spellings that sound too short or too different to be sure by ear.
    private static let spelled = ["డౌన్": "down", "అప్": "up", "అవుట్": "out", "ఔట్": "out", "పాజ్": "pause", "న్యూ": "new", "ట్యాబ్": "tab", "టాబ్": "tab", "విండో": "window", "విండోను": "window",
                                  "అండూ": "undo", "అన్డూ": "undo", "రీడూ": "redo", "జూమ్": "zoom", "వాల్యూమ్": "volume", "వాల్యూం": "volume", "క్లోజ్": "close", "లాంచ్": "launch"]

    /// The English word a Telugu spelling stands for: ఓపెన్ is "open", స్క్రోల్ is "scroll".
    private static func english(_ word: String, _ plain: String) -> String {
        guard word.unicodeScalars.contains(where: { (0x0C00...0x0C7F).contains($0.value) }) else { return word.lowercased() }
        if let sure = spelled[word.replacingOccurrences(of: "\u{200C}", with: "")] { return sure }
        let sound = SoundAlike.sounds(word)
        let known = ["open", "start", "launch", "close", "quit", "scroll", "down", "up", "copy", "paste", "undo", "redo", "select", "all", "pause", "resume", "zoom", "in", "out", "window", "tab", "new", "volume", "sound", "music", "song", "video"]
        let best = known.map { ($0, SoundAlike.score(sound, SoundAlike.sounds($0))) }.max { $0.1 < $1.1 }
        return best.map { $0.1 >= 0.84 ? $0.0 : plain } ?? plain
    }

    /// The English form of a short Telugu command, or nil when it is something else.
    public static func command(_ text: String) -> String? {
        // The mark in ఫోటోషాప్‌ని splits the name from its ending.
        var words = text.split { $0.isWhitespace || ",.!?।".contains($0) }.flatMap { w -> [String] in
            let parts = String(w).unicodeScalars.split(separator: "\u{200C}").map { String(String.UnicodeScalarView($0)) }
            return parts.count == 2 && marks.contains(plain(parts[1])) ? [parts[0]] : [String(w)]
        }
        guard (2...9).contains(words.count) else { return nil }
        while let last = words.last, around.contains(plain(last)), words.count > 1 { words.removeLast() }
        while let first = words.first, around.contains(plain(first)), words.count > 1 { words.removeFirst() }
        let ends = plain(words.last ?? "")

        func name(_ list: ArraySlice<String>) -> String? {
            var n = Array(list)
            while let last = n.last, marks.contains(plain(last)) || (around.contains(plain(last)) && n.count > 1) { n.removeLast() }
            guard (1...5).contains(n.count), !n.contains(where: { verbs.contains(plain($0)) || dos.contains(plain($0)) }) else { return nil }
            return n.joined(separator: " ")
        }
        if louder.contains(ends) || quieter.contains(ends), words.count <= 3, let first = words.first, sounds.contains(english(first, plain(first))) || sounds.contains(plain(first)) {
            return louder.contains(ends) ? "volume up" : "volume down"
        }
        if opens.contains(ends) { return name(words.dropLast()).map { "open \($0)" } }
        if goes.contains(ends), words.count > 2, ["ki", "ku", "loki"].contains(plain(words[words.count - 2])) { return name(words.dropLast()).map { "open \($0)" } }
        // ఓపెన్ ఫోటోషాప్: English order in Telugu letters.
        if !dos.contains(ends), let first = words.first, !first.allSatisfy(\.isASCII), english(first, plain(first)) == "open" { return name(words.dropFirst()).map { "open \($0)" } }
        guard dos.contains(ends) else { return nil }
        words.removeLast()
        // "Volume ekkuva cheyyi" is "make the volume more".
        if words.count == 2, sounds.contains(english(words[0], plain(words[0]))) {
            if louder.contains(plain(words[1])) { return "volume up" }
            if quieter.contains(plain(words[1])) { return "volume down" }
        }
        let said = words.map { english($0, plain($0)) }
        let line = squeeze(said.joined(separator: " "))
        if let hit = commands.first(where: { $0.said.contains(line) }) { return hit.means }
        guard let verb = said.last, words.count > 1 else { return nil }
        switch verb {
        case "open", "start", "launch": return name(words.dropLast()).map { "open \($0)" }
        case "quit": return name(words.dropLast()).map { "quit \($0)" }
        default: return nil
        }
    }
}
