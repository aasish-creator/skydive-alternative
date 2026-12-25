import Foundation
import Testing
@testable import DiveCore

// What keeps a request moving once it has started: several steps from one picture, no waiting for a running clock,
// no cold start in the middle, and no long hold for a noise in the room.

private func button(_ name: String, _ x: Double, _ y: Double, _ role: String = "button", on: Bool? = nil) -> Target {
    Target(role: role, label: name, checked: on, rect: CGRect(x: x, y: y, width: 40, height: 20))
}
private let canvas = CGPoint(x: 600, y: 400)

// MARK: several steps from one picture

@Test func aPlaceHoldsWhileTheControlsAroundItStay() {
    let tools = [button("Brush", 0, 0), button("Eraser", 0, 40), button("0:12", 0, 80)]
    #expect(Steady.holds([canvas], before: tools, now: tools))
    // A tool that is now on, a running clock and a new Undo button far away change nothing about the canvas.
    let after = [button("Brush", 0, 0, on: true), button("Eraser", 0, 40, on: false), button("0:13", 0, 80), button("Undo", 80, 0)]
    #expect(Steady.holds([canvas], before: tools, now: after))
    // A canvas app that names nothing at all.
    #expect(Steady.holds([canvas], before: [], now: []))
}

@Test func aPlaceIsGoneWhenSomethingOpensOrMoves() {
    let tools = (0..<8).map { button("Tool \($0)", 0, Double($0) * 40) }
    // A menu opened over the place, also when the place lies between two of its rows.
    let menu = tools + [button("Copy", 560, 360, "menuitem"), button("Paste", 560, 390, "menuitem"), button("Lock", 560, 440, "menuitem")]
    #expect(!Steady.holds([CGPoint(x: 580, y: 425)], before: tools, now: menu))
    #expect(!Steady.holds([canvas], before: tools, now: tools + [button("Save", 590, 395)]))
    // The page moved.
    #expect(!Steady.holds([canvas], before: tools, now: tools.map { button($0.label, 0, $0.rect.minY - 90) }))
    // The control that was there is gone.
    let there = tools + [button("Next", 590, 390)]
    #expect(!Steady.holds([canvas], before: there, now: tools))
    // One place of a stroke is enough.
    #expect(!Steady.holds([CGPoint(x: 300, y: 300), canvas], before: tools, now: tools + [button("Save", 590, 395)]))
}

@Test func aRowThatMovedUpIsAnotherRow() {
    func rows(_ from: Int) -> [Target] { (0..<4).map { button("Invoice \(from + $0)", 0, Double($0) * 20, "row") } + (0..<20).map { button("Tool \($0)", 200, Double($0) * 20) } }
    #expect(!Steady.holds([CGPoint(x: 10, y: 10)], before: rows(12), now: rows(13)))
    #expect(Steady.holds([canvas], before: rows(12), now: rows(12)))
    let tools = (0..<20).map { button("Tool \($0)", 200, Double($0) * 20) }
    #expect(!Steady.holds([CGPoint(x: 10, y: 10)], before: tools + [button("Re: Invoice 12", 0, 0)], now: tools + [button("Re: Invoice 13", 0, 0)]))
    #expect(Steady.holds([CGPoint(x: 10, y: 10)], before: tools + [button("0:12 / 3:40", 0, 0)], now: tools + [button("0:13 / 3:40", 0, 0)]))
}

@Test func aListCutShortIsNoProofThatNothingOpened() {
    let all = (0..<100).map { button("Row \($0)x", 0, Double($0) * 20) }
    #expect(Steady.holds([canvas], before: all, now: Array(all.prefix(95)), whole: false))
    #expect(!Steady.holds([canvas], before: all, now: Array(all.prefix(60)), whole: false))
    #expect(!Steady.holds([canvas], before: all, now: [], whole: false))
    // The list from the picture was the short one: what it did not hold may be new, so only places away from that are safe.
    #expect(!Steady.holds([CGPoint(x: 10, y: 1950)], before: Array(all.prefix(60)), now: all, whole: false))
    #expect(Steady.holds([canvas], before: Array(all.prefix(60)), now: all, whole: false))
    #expect(!Steady.holds([canvas], before: Array(all.prefix(60)), now: all + [button("Delete", 590, 395)], whole: false))
    // Nothing was read at all, so nothing is known.
    #expect(!Steady.holds([canvas], before: [], now: all, whole: false) && !Steady.holds([canvas], before: [], now: [], whole: false))
}

@Test func aMenuOverAPlaceIsSeenWithoutAnyControls() {
    let window = Place(app: "", rect: CGRect(x: 0, y: 0, width: 900, height: 700), pid: 1, id: 10)
    let menu = Place(app: "", rect: CGRect(x: 550, y: 350, width: 120, height: 200), pid: 1, id: 11)
    #expect(Place.over(canvas, [window]) != Place.over(canvas, [menu, window]))
    #expect(Place.over(CGPoint(x: 100, y: 100), [window]) == Place.over(CGPoint(x: 100, y: 100), [menu, window]))
}

@Test func aShortStrokeIsAClick() {
    func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
    #expect(Stroke.isClick([p(500, 300), p(500, 300)], onOne: false) && Stroke.isClick([p(500, 300), p(515, 310)], onOne: false))
    #expect(!Stroke.isClick([p(500, 300), p(560, 300)], onOne: false))
    // A circle ends where it began, but it is wide.
    let circle = [p(500, 300), p(560, 340), p(500, 380), p(440, 340), p(500, 300)]
    #expect(!Stroke.isClick(circle, onOne: false))
    // On a thing with a name or words, there and back is a click.
    #expect(Stroke.isClick(circle, onOne: false, named: true) && !Stroke.isClick([p(500, 300), p(560, 300)], onOne: false, named: true))
    // Down and up on the same button is a click, however long the way.
    #expect(Stroke.isClick([p(500, 300), p(700, 300)], onOne: true))
}

@Test func anUnaskedSendFromAPictureStillAsks() {
    func keeps(_ step: Step, _ target: Target?, _ words: String) -> Bool { Safety.keepsQuestion(step, target: target, focus: nil, words: [words]) }
    #expect(keeps(.point(1, 1, "Send"), nil, "write an email to Bob") && keeps(.point(1, 1, "blue arrow"), button("Send", 0, 0), "write an email to Bob"))
    #expect(!keeps(.point(1, 1, "Send"), nil, "send Bob an email") && !keeps(.point(1, 1, "red box"), nil, "click the red box"))
    #expect(keeps(.drag([Dot(1, 1), Dot(40, 1)], "line"), button("Send", 0, 0), "write an email to Bob"))
}

@Test func strokesAreRead() {
    #expect(Step.parse("drag 100 200 300 240 \"red line\"") == .drag([Dot(100, 200), Dot(300, 240)], "red line"))
    #expect(Step.parse("drag 1 2 3 4 5 6 \"curve\"") == .drag([Dot(1, 2), Dot(3, 4), Dot(5, 6)], "curve"))
    // One place is no stroke, half a place is a slip, and a stroke needs a name.
    for bad in ["drag 100 200 \"dot\"", "drag 1 2 3 \"x\"", "drag 1 2 3 4", "drag 1 2 3 4 \"\"", "drag a b c d \"x\"", "drag"] { #expect(Step.parse(bad) == nil, "\(bad)") }
    let long = "drag " + (0..<Step.mostDots + 1).map { "\($0) \($0)" }.joined(separator: " ") + " \"x\""
    #expect(Step.parse(long) == nil)
}

/// The words of a talk hold, as in the engine: noise and finished words end only the talk.
@Test func aNoiseDoesNotEndTheWaitAfterTheName() {
    var h = Hush()
    h.wait(3, at: 5); h.sound(at: 5.2); h.clear()
    #expect(h.holds(at: 7.9) && !h.holds(at: 8.1))
    h.wait(3, at: 9); h.done()
    #expect(!h.holds(at: 9.1))
}

@Test func theOwnersOwnWordsHoldAfterALongTalk() {
    var h = Hush()
    for i in 0..<20 { h.words("talk \(i)", at: Double(i) * 0.5) }
    #expect(!h.holds(at: 9.6))
    h.words("no don't send that", at: 9.7, mine: true)
    #expect(h.holds(at: 10.5) && !h.holds(at: 11))
    // Once a request is dealt with, the next words count as new talk.
    h.done(); h.words("make it blue", at: 11)
    #expect(h.holds(at: 12))
}

@Test func strokesKeepTheRules() {
    func go(_ name: String, _ ends: Target?, _ bundle: String = "com.example.paint") -> Verdict { Safety.check(.drag([Dot(1, 1), Dot(9, 9)], name), target: ends, focus: nil, bundle: bundle) }
    #expect(go("red curve", nil) == .allow)
    // Dropping something on the Trash, or on a control that sends or deletes, asks like a click there.
    #expect(go("photo", Target(role: "row", label: "Trash")) != .allow && go("move to bin", nil) != .allow)
    // In Finder a drag moves files.
    #expect(go("photo", nil, "com.apple.finder") != .allow)
}

@Test func aStrokeIsMadeOfShortMoves() {
    let line = Stroke.path([CGPoint(x: 0, y: 0), CGPoint(x: 80, y: 0), CGPoint(x: 80, y: 4)])
    #expect(line.count == 11 && line[0] == CGPoint(x: 8, y: 0) && line[9] == CGPoint(x: 80, y: 0) && line.last == CGPoint(x: 80, y: 4))
    // Across several screens it stays a matter of seconds.
    #expect(Stroke.path((0..<60).map { CGPoint(x: $0 % 2 == 0 ? 0 : 3000, y: Double($0)) }).count <= 600)
}

@Test func aPictureEndsWhereThePageMoves() {
    for line in ["scroll down 9", "open Notes", "web google \"x\"", "window 2", "back 3", "key pagedown", "key cmd+plus", "key space"] { #expect(Step.parse(line)?.shifts == true, "\(line)") }
    for line in ["point 1 2 \"x\"", "drag 1 2 3 4 \"x\"", "click 3", "type \"x\"", "key cmd+z", "key b", "key escape"] { #expect(Step.parse(line)?.shifts == false, "\(line)") }
}

@Test func theRulesSpeakOfManyStepsPerPicture() {
    #expect(Prompt.system.contains("One picture is good for many steps"))
    #expect(!Prompt.system.contains("Give one point, then see again"))
    #expect(Prompt.system.contains("drag X Y X Y"))
}

// MARK: a screen that never stands still

@Test func aRunningClockIsAStillScreen() {
    func song(_ time: String) -> [Target] { [button("Pause", 0, 0), button(time, 60, 0, "text")] }
    #expect(Target.still(song("1:09"), song("1:10")) && Target.still(song("9:59"), song("10:00")))
    #expect(!Target.still(song("1:09"), [button("Play", 0, 0), button("1:10", 60, 0, "text")]))
    #expect(!Target.still(song("1:09"), song("1:09").dropLast()))
    #expect(!Target.still(song("1:09"), [button("Pause", 0, 5), button("1:09", 60, 0, "text")]))
    #expect(!Target.still([button("Wi-Fi", 0, 0, on: true)], [button("Wi-Fi", 0, 0, on: false)]))
    // Where a number can be what the step changed, only a clock may differ.
    #expect(Target.still(song("1:09"), song("1:10"), counts: false) && !Target.still(song("12"), song("13"), counts: false))
}

@Test func aListCutShortByASlowMacCanBeStill() {
    let all = (0..<100).map { button("Row \($0 % 7)x", 0, Double($0) * 20) }
    #expect(!Target.still(Array(all.prefix(80)), Array(all.prefix(95))))
    #expect(Target.still(Array(all.prefix(80)), Array(all.prefix(95)), whole: false))
    #expect(!Target.still(Array(all.prefix(20)), all, whole: false) && !Target.still(Array(all.dropFirst().prefix(80)), all, whole: false))
}

@Test func slowReadsDoNotAddUpToSeconds() async throws {
    // A loaded Mac: 300 ms for each read, and a screen that keeps moving.
    var clock = 0.0, reads = 0
    _ = try await Settle.wait(readMS: 300, look: { clock += 300; reads += 1; return reads }, same: { $0 == $1 }, changed: { _ in true },
                              sleep: { clock += Double($0) }, now: { clock }, early: nil)
    #expect(clock <= Settle.longest + 400, "\(clock)")
}

// MARK: no cold start in the middle

/// A stand-in for Claude Code: slow to start, then it answers every turn at once. Each start adds a line to `starts`.
private func answering(_ root: URL) throws -> (program: String, starts: () -> Int) {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let program = root.appendingPathComponent("claude").path, log = root.appendingPathComponent("starts").path
    let word = #"{"type":"stream_event","event":{"delta":{"type":"text_delta","text":"done"}}}"#, end = #"{"type":"result","is_error":false}"#
    try "#!/bin/sh\necho start >> '\(log)'\nsleep 0.3\nwhile read turn; do echo '\(word)'; echo '\(end)'; done\n".write(toFile: program, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program)
    return (program, { ((try? String(contentsOfFile: log, encoding: .utf8)) ?? "").split(separator: "\n").count })
}

@Test func aLongRequestNeverStartsCold() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("sthyra-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: root) }
    let fake = try answering(root)
    let s = ClaudeSession(model: "claude-sonnet-5-6", quick: true, folder: root, program: fake.program); defer { s.stop() }
    func turn() async throws { for try await _ in s.lines(for: "t", picture: nil) {} }
    func wait(_ done: () -> Bool) async throws { for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(20)) } }
    #expect(s.cold)
    try await turn(); try await wait { !s.cold }
    #expect(!s.cold && !s.tired)
    for _ in 0..<20 { try await turn() }
    // Before, it started again after 16 turns, in the middle of the request.
    #expect(fake.starts() == 1); #expect(s.tired)
    // The request is over: now it starts clean, and says so until its slow first turn is done.
    s.rest(); try await wait { s.cold }
    #expect(s.cold && !s.tired)
    try await wait { fake.starts() == 2 && !s.cold }
    #expect(fake.starts() == 2 && !s.cold)
    // A short request leaves the session as it is.
    try await turn(); s.rest()
    try await Task.sleep(for: .milliseconds(200))
    #expect(fake.starts() == 2 && !s.cold)
}

// MARK: noise in the room

@Test func aNoiseHoldsTheWorkOnlyForAMoment() {
    var h = Hush()
    #expect(!h.holds(at: 10))
    h.sound(at: 10)
    #expect(h.holds(at: 10.3) && !h.holds(at: 10.6))
    // It was a cough: the work goes on at once.
    h.sound(at: 20); h.clear()
    #expect(!h.holds(at: 20.05))
}

@Test func wordsHoldTheWorkUntilTheyEnd() {
    var h = Hush()
    h.sound(at: 0); h.words("no", at: 0.3); h.words("no the", at: 0.6); h.words("no the other", at: 1.2)
    #expect(h.holds(at: 2.1) && !h.holds(at: 2.4))
    // The same words again are not more talk.
    h.words("no the other", at: 2.3)
    #expect(!h.holds(at: 2.4))
}

@Test func aTalkingRoomCannotHoldTheWorkForEver() {
    var h = Hush()
    for i in 0..<60 { h.words("talk \(i)", at: Double(i) * 0.5) }
    #expect(!h.holds(at: 30))
    // Later talk counts again.
    h.words("stop that", at: 60)
    #expect(h.holds(at: 60.5))
}

@Test func afterItsNameItWaitsForTheWords() {
    var h = Hush()
    h.wait(3, at: 5)
    #expect(h.holds(at: 7.9) && !h.holds(at: 8.1))
}

@Test func aStoppedRequestCanGoOn() {
    for words in ["go on", "carry on", "continue"] { #expect(OpenTalk.kind(words) == .request, "\(words)") }
}
