import Foundation

/// The wait after an action, until two reads of the screen agree. The first read that shows a change goes out at once, so the AI can think
/// about the next step while the later reads check that the screen stays as it is. All times are in milliseconds.
public enum Settle {
    /// A slower read is not worth an extra one soon after the action.
    static let quickRead = 60.0
    static let soon = 40.0, first = 100.0
    /// Two reads this far apart must agree, from the start of one to the start of the other.
    static let apart = 110.0
    /// The last read begins no sooner than this. Many windows and pages come in two parts, and a menu or a sheet needs a moment to begin.
    static let patient = 210.0
    /// A screen that never stops, such as a video page, is taken as it is after this.
    static let longest = 700.0, most = 12

    /// `early` gets one read, before the screen is known to be still. Whoever takes it must drop it if the result differs.
    /// Without it there is no extra read soon after the action.
    public static func wait<S>(readMS: Double, look: () async throws -> S, same: (S, S) -> Bool, changed: (S) -> Bool,
                               sleep: (Int) async throws -> Void, now: () -> Double, early: ((S) -> Void)?) async throws -> S {
        let began = now()
        // `since` is when the first of the reads that agree began.
        var waiting = early, last: S?, since = 0.0, due = early != nil && readMS <= quickRead ? soon : first
        for _ in 1..<most {
            let left = due - (now() - began)
            if left > 0 { try await sleep(Int(left.rounded(.up))) }
            let start = now() - began, next = try await look()
            // Only a screen that already changed is worth a turn: the old one would be wrong a moment later.
            if waiting != nil, changed(next) { waiting?(next); waiting = nil }
            if let last, same(last, next) {
                if start - since >= apart, start >= patient { return next }
            } else { since = start }
            last = next
            let spent = now() - began
            if spent >= longest { return next }
            // A slow read already took most of the time between two reads. A short rest lets the app draw.
            due = start < first ? first : max(since + apart, patient, spent + 15)
        }
        return try await look()
    }
}

/// How often one request may start its next turn early. A turn that is thrown away still uses the owner's plan or money.
public struct NextTurn: Sendable {
    private var left: Int, resting = false
    public private(set) var used = 0, dropped = 0

    public init(allowed: Int) { left = allowed }

    /// Not right after a dropped turn: the AI session that got it may still be writing its answer.
    public var ready: Bool { left > 0 && !resting }
    public mutating func round() { resting = false }
    public mutating func took() { used += 1 }
    public mutating func drop() { left -= 1; dropped += 1; resting = true }
}

/// Opens the connection to an AI server while the owner starts to talk, so the request does not wait for it.
/// It carries no key and nothing from the screen: only an empty HEAD request to a server the owner already chose.
final class Preconnect: @unchecked Sendable {
    /// Measured on 2026-12-22: after 32 idle seconds the connections to Anthropic, OpenAI and OpenRouter were still open.
    static let idle: Duration = .seconds(30)
    private let lock = NSLock()
    private var last: ContinuousClock.Instant?

    /// A real request just used the connection.
    func used() { lock.withLock { last = .now } }

    func open(_ server: URL, _ net: URLSession) {
        guard server.scheme == "https", var root = URLComponents(url: server, resolvingAgainstBaseURL: false) else { return }
        let due = lock.withLock { () -> Bool in
            if let last, last.duration(to: .now) < Self.idle { return false }
            last = .now
            return true
        }
        root.path = "/"; root.query = nil; root.user = nil; root.password = nil
        guard due, let url = root.url else { return }
        var r = URLRequest(url: url)
        r.httpMethod = "HEAD"; r.timeoutInterval = 5
        Task.detached { _ = try? await net.data(for: r) }
    }
}
