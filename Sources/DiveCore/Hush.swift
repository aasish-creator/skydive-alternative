import Foundation

/// How long running work waits while someone talks near an open microphone. The words may change the work, so it holds still for them.
/// A cough, music or other people must not stop it for long: a room that never goes quiet holds it once, for a few seconds.
/// Times are seconds on any clock that only goes forward.
public struct Hush: Sendable {
    /// After a first sound, which may be a cough, and after new words.
    static let afterSound = 0.5, afterWords = 1.1
    /// The longest hold for one stretch of talk, and the quiet that ends such a stretch.
    static let longest = 5.0, quiet = 2.0

    private var until = -Double.infinity, named = -Double.infinity, since = 0.0, last = -Double.infinity, heard = ""

    public init() {}

    public func holds(at now: Double) -> Bool { max(until, named) > now }

    public mutating func sound(at now: Double) { heard = ""; talk(now, Self.afterSound) }

    /// The words so far. The same words again are not more talk. `mine` are words for Sthyra or a correction: those hold after a long talk too.
    public mutating func words(_ text: String, at now: Double, mine: Bool = false) {
        guard text != heard else { return }
        heard = text
        talk(now, Self.afterWords)
        if mine { until = max(until, now + Self.afterWords) }
    }

    /// The owner said the name, so more words follow.
    public mutating func wait(_ seconds: Double, at now: Double) { named = max(named, now + seconds) }

    /// It was no speech, or that talk is over. The wait after the name goes on.
    public mutating func clear() { until = -.infinity }

    /// The owner's request has been dealt with. What comes next is new talk.
    public mutating func done() { until = -.infinity; named = -.infinity; last = -.infinity }

    private mutating func talk(_ now: Double, _ hold: Double) {
        if now - last > Self.quiet { since = now }
        last = now
        if now - since < Self.longest { until = max(until, now + hold) }
    }
}
