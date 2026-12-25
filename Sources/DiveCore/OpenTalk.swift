import Foundation

/// What to do with words from the always-on microphone, before any model sees them.
public enum OpenTalk: Equatable, Sendable {
    case ignore, stop, off, request

    // The words are in Words, by language. `words` is English plus the language picked under Listening.

    static func key(_ s: String) -> String {
        s.lowercased().unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ")
    }

    /// `key` without accents, the form every word list is matched in: "Stůj!" is "stuj".
    public static func plain(_ s: String) -> String { key(Words.fold(s)) }

    /// The text starts with one of `phrases`, as whole words.
    private static func starts(_ k: String, _ phrases: Set<String>) -> Bool {
        phrases.contains { k == $0 || k.hasPrefix($0 + " ") }
    }

    public static func kind(_ text: String, words: Spoken = .current) -> OpenTalk {
        let k = plain(text)
        if k.isEmpty || words.fillers.contains(k) { return .ignore }
        if only(k, words.offs, words.polite) { return .off }
        return only(k, words.stops, words.polite) ? .stop : .request
    }

    /// Nothing but these phrases, said once or more, with polite words around them: "stop, stop!" and "okay, can you stop, please?".
    private static func only(_ k: String, _ phrases: Set<String>, _ polite: Set<String>) -> Bool {
        if phrases.contains(k) { return true }
        let w = k.split(separator: " ").map(String.init)
        guard w.count <= 8 else { return false }
        // Every way to read the first `n` words as such phrases: whether one can, and whether a real one was among them.
        var plain = [Bool](repeating: false, count: w.count + 1), real = plain
        plain[0] = true
        for from in w.indices where plain[from] || real[from] {
            for to in (from + 1)...w.count {
                let bit = w[from..<to].joined(separator: " ")
                if phrases.contains(bit) { real[to] = true }
                if polite.contains(bit) { plain[to] = plain[to] || plain[from]; real[to] = real[to] || real[from] }
            }
        }
        return real[w.count]
    }

    /// How speech recognition writes the name. "Sthyra" is no English word, so it comes back as "Sthira", "Sphera", "Stira", "Sira"
    /// or "Syrah", and "Hey Sthyra" in one breath as "PaySthira", "Hase Thera" or "Pace Fira". Ordinary words it turns into,
    /// such as "Steel", count only when a comma sets them apart. First names like "Sarah" never do.
    private static let name: String = {
        let own = #"s(?:[tp]h?|[fvkcl])?(?:y|i|e|ee|ea|ai)r+ah?"#
        let words = #"(?:stirr?|steer|steel|stirrup|spiral|sterile)(?=[,.!?:])"#
        let oneBreath = #"(?:hey|hay|hase|haste|hayes|pays?|pace|ace|case|phase)\s*s?(?:th|ph|f)(?:y|i|e|eo)r+ah?"#
        return #"(?i)^\s*(?:(?:(?:hey|hay|hi|okay|ok|ahoj|hallo|hej)[, ]+)?(?:"# + own + "|" + words + ")|" + oneBreath + ")"
    }()

    /// Only the name, so the request comes next.
    public static func calls(_ text: String) -> Bool { text.range(of: name + #"[\s,.!?:]*$"#, options: .regularExpression) != nil }

    /// Words said a moment after the name alone, as if the name had come with them. `direct` gives them back.
    public static func named(_ text: String) -> String { "Sthyra, " + text }

    /// The request after Sthyra's name. Then there is no doubt who the words are for.
    public static func direct(_ text: String) -> String? {
        text.range(of: name + #"\b[,.!?: ]+(?=\S)"#, options: .regularExpression).map { String(text[$0.upperBound...]) }
    }

    /// The owner means the thing under the pointer.
    public static func points(_ text: String) -> Bool {
        text.range(of: #"(?i)\b(this|that|these|those|here|there|pointing|looking at)\b"#, options: .regularExpression) != nil
    }

    /// The owner is changing the work that is running, such as "no, the other one" or "stop, use Safari instead".
    public static func corrects(_ text: String, words: Spoken = .current) -> Bool {
        if starts(plain(text), words.corrections) { return true }
        return key(text).range(of: #"^((oh|ok|okay|hey|sorry|please|and|but) )*(no|nope|not|stop|wait|hold on|actually|cancel|don t|do not|never mind|nevermind|i mean|i meant|wrong|instead|rather|leave (it|that)|forget (it|that))\b|\binstead\b|\bnot (that|this)( one)?$"#, options: .regularExpression) != nil
    }

    /// The words only make sense after the work that is still running, such as "then send it".
    public static func follows(_ text: String, words: Spoken = .current) -> Bool {
        if starts(plain(text), words.follows) { return true }
        return key(text).range(of: #"^(and then|then|after (that|this)|next|when|once)\b"#, options: .regularExpression) != nil
    }

    /// A bare command word such as "open" still needs its object.
    private static let needsObject: Set<String> = ["open", "close", "search", "play", "type", "write", "click", "send", "find", "show", "make", "create", "set", "go", "switch", "scroll", "select",
                                                   "launch", "start", "quit", "delete", "add", "put", "take", "copy", "paste", "read", "turn", "press", "use", "move", "drag", "tell", "ask",
                                                   "email", "remind", "schedule", "summarize", "please", "could", "would", "where", "how", "why", "who"]
    /// A command that ends on one of these, straight after open, launch, switch to or go to, is whole.
    private static let appNames: Set<String> = ["notes", "safari", "chrome", "spotify", "mail", "slack", "finder", "terminal", "messages", "calendar", "music", "photos", "settings", "maps", "xcode",
                                                "zoom", "discord", "notion", "figma", "preview", "reminders", "whatsapp", "brave", "firefox", "arc", "telegram", "youtube", "gmail"]

    private static func opensApp(_ words: [String]) -> Bool {
        let n = words.count
        guard n >= 2, appNames.contains(words[n - 1]) else { return false }
        return ["open", "launch"].contains(words[n - 2]) || (n >= 3 && words[n - 2] == "to" && ["go", "switch"].contains(words[n - 3]))
    }

    /// Seconds of quiet that end a request: long when the sentence is plainly unfinished, short only for a bare "open <app>".
    /// Punctuation from a partial read is a guess, so it never shortens the wait.
    /// Engine treats anything under 1 as a whole request it may start planning, so keep unfinished at 1 or more.
    public static func pause(after text: String, words spoken: Spoken = .current) -> Double {
        let words = plain(text).split(separator: " ").map(String.init)
        guard let last = words.last else { return 0.8 }
        if spoken.unfinished.contains(last) { return 2.2 }
        let tail = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if tail.hasSuffix(",") || tail.hasSuffix("...") || tail.hasSuffix("\u{2026}") || tail.hasSuffix("-") { return 1.6 }
        if needsObject.contains(last) { return 1.6 }
        return opensApp(words) ? 0.6 : 0.8
    }

    /// An open microphone hears other people and videos, so it can refuse a risky step but never approve one.
    public static func refuses(_ text: String, words: Spoken = .current) -> Bool {
        words.refusals.contains(plain(text)) || kind(text, words: words) == .stop
    }

    /// A spoken yes to a question, from holding right Option only. The whole answer must be one of Words.approvals.
    public static func approves(_ text: String, words: Spoken = .current) -> Bool { words.approvals.contains(plain(text)) }
}
