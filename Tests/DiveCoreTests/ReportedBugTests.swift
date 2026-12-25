import Foundation
import Testing
@testable import DiveCore

// One test for each bug found in use, so none comes back.

private let english = Spoken.language("en")

@Test func politeAndRepeatedStopsStop() {
    for said in ["Stop", "Stop!", "Stop, please.", "Please stop", "Okay, stop.", "Can you stop?", "Stop, stop!", "Stop stop stop", "No, stop!", "Could you please stop now?", "Um, cancel that please", "Just stop it"] {
        #expect(OpenTalk.kind(said, words: english) == .stop, "\(said)")
        var r = Router()
        #expect(r.match(said, now: 0) == .stop, "\(said)")
    }
    for said in ["Stop listening, please", "Okay, stop listening"] { #expect(OpenTalk.kind(said, words: english) == .off, "\(said)") }
    #expect(OpenTalk.kind("Stopp, bitte", words: .language("de")) == .stop)
    #expect(OpenTalk.kind("Arrête, s'il te plaît", words: .language("fr")) == .stop)
    // Still requests, or a change of the running one.
    for said in ["Stop the timer", "Stop, use Safari instead", "Can you?", "Please", "Can you stop the music", "Cancel my order", "Wait for Anna", "Stop sharing my screen"] {
        #expect(OpenTalk.kind(said, words: english) != .stop, "\(said)")
    }
}

private func asks(_ label: String, _ role: String = "button") -> Bool {
    if case .confirm = Safety.check(.click(1), target: Target(role: role, label: label), focus: nil, bundle: "com.apple.finder") { return true }
    return false
}

@Test func riskyNamesAskAndHarmlessOnesDoNot() {
    for label in ["Move to Bin", "Empty Bin", "Make payment", "Logout", "Log off", "Sign out", "Signout", "Move to Trash", "Format", "Format…", "Format Disk", "Place order"] { #expect(asks(label), "\(label)") }
    for role in ["menu", "menuitem", "radio", "row"] { #expect(!asks("Format", role), "\(role)") }
    #expect(!asks("Format Painter") && !asks("Binary") && !asks("Combine"))
    #expect(!asks("Your order has shipped", "row"))
    for label in ["Delete", "Move to Bin", "Delete this whole conversation now", "Share with Anna"] { #expect(asks(label, "row"), "\(label)") }
    #expect(Safety.check(.key(["cmd", "shift", "t"]), target: nil, focus: nil, bundle: "com.apple.Safari") == .allow)
}

@Test func tellMeIsNotAMessage() {
    for said in ["Tell me what Anna wrote", "Tell us the weather", "Text me a reminder", "Message me when it is done"] { #expect(!Safety.askedToSend(said), "\(said)") }
    for said in ["Tell Anna I'm late", "Text Anna hello", "Okay, so text Anna hello", "Tell me what it says, then send it to Anna"] { #expect(Safety.askedToSend(said), "\(said)") }
}

@Test func stepsOnOneLineAreNeverText() {
    #expect(Step.pieces("open Spotify | look").map { Step.parse($0) } == [.open("Spotify"), .look])
    #expect(Step.pieces(#"type 3 "On my way" | click 5 "Send""#).map { Step.parse($0) } == [.type(3, "On my way"), .click(5)])
    #expect(Step.pieces(#"say "ok" | done"#).map { Step.parse($0) } == [.say("ok"), .done])
    #expect(Step.pieces("open Notes | wait").map { Step.parse($0) } == [.open("Notes"), nil])
    for whole in [#"type "a | b""#, #"type 3 "say \"hi | there\" now""#, #"note "x | y""#, "say red | green", #"type 3 "5" | wide""#] { #expect(Step.pieces(whole) == [whole], "\(whole)") }
}

@Test func playingWhatASearchFindsWaitsForTheSearch() {
    #expect(Clauses.tasks("Search for Coldplay on Spotify and also play the first song") == nil)
    #expect(Clauses.tasks("Search for flights to Rome and also set a timer for 10 minutes")?.count == 2)
}

@Test func aSearchTakesOnlyItsOwnWords() {
    func match(_ s: String) -> Local? { var r = Router(); return r.match(s, now: 0) }
    for said in ["Google the weather in Paris and text it to Anna", "Search YouTube for jazz. Open Notes.", "Search YouTube for jazz, open Notes", "Google how to write a letter and send it to Bob"] { #expect(match(said) == nil, "\(said)") }
    #expect(match("Google the weather in Paris") == .steps([.web("google", "the weather in Paris")]))
    #expect(match("Search YouTube for rock and roll") == .steps([.web("youtube", "rock and roll")]))
    #expect(match("Google how to set up and start a business") == .steps([.web("google", "how to set up and start a business")]))
    #expect(Sites.inApp("search for jazz. Open Notes", bundle: "com.spotify.client") == nil)
}

@Test func filesAreNotWebsitesAndOpenUpIsOpen() {
    func match(_ s: String) -> Local? { var r = Router(); return r.match(s, now: 0) }
    for file in ["report.pdf", "budget.zip", "notes.md", "Budget.xlsx"] { #expect(match("Open \(file)") == .steps([.open(file)]), "\(file)") }
    #expect(match("Open example.com") == .steps([.web("example.com", "")]))
    #expect(match("Open character.ai") == .steps([.web("character.ai", "")]))
    #expect(match("Open www.zip.md") == .steps([.web("www.zip.md", "")]))
    #expect(Step.parse("web report.pdf") == nil)
    #expect(match("Open up Notes") == .steps([.open("Notes")]))
}

@Test func everydayCommandsNeedNoAI() {
    func match(_ s: String) -> Local? { var r = Router(); return r.match(s, now: 0) }
    for said in ["Launch Notes", "Okay. Open Notes.", "Um, open Notes", "So, open the Notes app please"] { #expect(match(said) == .steps([.open("Notes")]), "\(said)") }
    #expect(match("Quit Notes") == .quit("Notes"))
    #expect(match("Close the window") == .closeWindow)
    #expect(match("Volume up") == .media(.louder) && match("Turn the volume down a bit") == .media(.quieter))
    #expect(match("Pause") == .media(.pause) && match("Pause the music") == .media(.pause) && match("Resume") == .media(.resume))
    #expect(match("Next song") == .media(.next) && match("Skip this song") == .media(.next) && match("Previous track") == .media(.previous))
    for said in ["Quit it", "Quit all apps", "Pause the timer", "Quit Notes and open Mail", "Close the window on the left", "Close that window", "Turn up the heating"] { #expect(match(said) == nil, "\(said)") }
}

@Test func typingAccentsNeverSwitchesHandsFree() {
    var p = TalkPress()
    // é with right Option: the key, then e, twice in a row.
    #expect(p.down(at: 0) == .start && p.typed() == .cancel && p.up(at: 0.08) == .none)
    #expect(p.down(at: 0.2) == .start && p.typed() == .cancel && p.up(at: 0.28) == .none)
    // A tap, some typing, then the key again.
    #expect(p.down(at: 1) == .start && p.up(at: 1.08) == .stop && p.typed() == .none && p.down(at: 1.2) == .start && p.up(at: 1.6) == .stop)
    // Two real taps still work.
    #expect(p.down(at: 3) == .start && p.up(at: 3.08) == .stop && p.down(at: 3.2) == .toggleHandsFree)
}

// MARK: - Apps, keys, the pointer, setup

private func folder() throws -> URL {
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("sthyra-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
    return f
}

/// Bug 12: apps in a folder of their own, such as Adobe's.
@Test func appsInFoldersAreFound() throws {
    let root = try folder(); defer { try? FileManager.default.removeItem(at: root) }
    for path in ["Notes.app", "Adobe Photoshop 2026/Adobe Photoshop 2026.app", "Adobe Photoshop 2027/Adobe Photoshop 2027.app",
                 "Adobe Photoshop 2027/Uninstall Adobe Photoshop 2027.app", "Maxon Cinema 4D 2027/Cinema 4D.app", "Utilities/Deep.app",
                 "Work/Notes.app", "Outer.app/Contents/Inner.app"] {
        try FileManager.default.createDirectory(at: root.appendingPathComponent(path), withIntermediateDirectories: true)
    }
    let apps = AppList(roots: [root], deep: [root], key: OpenTalk.key)
    func path(_ name: String) -> String? { apps.index[OpenTalk.key(name)].map { String($0.standardizedFileURL.path.dropFirst(root.standardizedFileURL.path.count + 1)) } }
    #expect(path("Cinema 4D") == "Maxon Cinema 4D 2027/Cinema 4D.app")
    #expect(path("Adobe Photoshop 2026") == "Adobe Photoshop 2026/Adobe Photoshop 2026.app")
    // The newest one, and never its uninstaller.
    #expect(path("Photoshop") == "Adobe Photoshop 2027/Adobe Photoshop 2027.app")
    #expect(path("Adobe Photoshop") == path("Photoshop"))
    #expect(!apps.names.contains { $0.contains("Uninstall") }); #expect(!apps.index.keys.contains { $0.contains("uninstall") })
    #expect(path("Notes") != nil); #expect(path("Deep") == nil); #expect(path("Inner") == nil)
    // Folders are left alone where that was not asked for.
    #expect(AppList(roots: [root], key: OpenTalk.key).index["cinema 4d"] == nil)
}

/// Bug 16: with several requests running, keys still go to an app that macOS names no owner for.
@Test func keysGoOnceTheAppIsSteady() {
    #expect(!KeyOwner.ready(owner: nil, wanted: 20, ownerIsApp: false, alone: false))
    #expect(KeyOwner.ready(owner: nil, wanted: 20, ownerIsApp: false, alone: false, steady: true))
    #expect(KeyOwner.ready(owner: 30, wanted: 20, ownerIsApp: false, alone: false, steady: true))
    // Never while another real app has the keyboard.
    #expect(!KeyOwner.ready(owner: 30, wanted: 20, ownerIsApp: true, alone: false, steady: true))
}

/// Bug 17: the place the owner points at counts, not the one Sthyra moved the pointer to.
@Test func pointerBelongsToWhoMovedIt() {
    let here = CGPoint(x: 100, y: 100)
    #expect(Aim.owners(here, left: nil) == here)
    #expect(Aim.owners(here, left: CGPoint(x: 101, y: 100)) == nil)
    #expect(Aim.owners(here, left: CGPoint(x: 300, y: 100)) == here)
}

/// Bug 22: a download that broke off is not an installed model.
@Test func halfADownloadIsNotInstalled() throws {
    let root = try folder(); defer { try? FileManager.default.removeItem(at: root) }
    let fm = FileManager.default, blob = root.appendingPathComponent("blob").path
    #expect(!SpeechLanguage.Model.finished(root.path))
    try "{}".write(toFile: root.path + "/config.json", atomically: true, encoding: .utf8)
    #expect(!SpeechLanguage.Model.finished(root.path))
    // The link is there, the file behind it is not.
    try fm.createSymbolicLink(atPath: root.path + "/model.safetensors", withDestinationPath: blob)
    #expect(!SpeechLanguage.Model.finished(root.path))
    try "x".write(toFile: blob, atomically: true, encoding: .utf8)
    #expect(SpeechLanguage.Model.finished(root.path))
}

/// Bug 27: a bad new copy must leave the installed app as it is, and a good one takes its place.
@Test func aBadCopyNeverReplacesTheApp() throws {
    let root = try folder(); defer { try? FileManager.default.removeItem(at: root) }
    let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Support/replace-app").path
    func run(_ program: String, _ arguments: [String]) throws -> Int32 {
        let p = Process(); p.executableURL = URL(fileURLWithPath: program); p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit(); return p.terminationStatus
    }
    func app(_ name: String, _ words: String) throws -> String {
        let path = root.path + "/" + name, mac = path + "/Contents/MacOS"
        try FileManager.default.createDirectory(atPath: mac, withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: mac + "/Test")
        try FileManager.default.createDirectory(atPath: path + "/Contents/Resources", withIntermediateDirectories: true)
        try words.write(toFile: path + "/Contents/Resources/words", atomically: true, encoding: .utf8)
        let plist: [String: Any] = ["CFBundleExecutable": "Test", "CFBundleIdentifier": "local.sthyra.test", "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: URL(fileURLWithPath: path + "/Contents/Info.plist"))
        #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", path]) == 0)
        return path
    }
    func words(_ path: String) -> String? { try? String(contentsOfFile: path + "/Contents/Resources/words", encoding: .utf8) }
    let installed = try app("Test App.app", "old"), bad = try app("bad.app", "bad"), good = try app("good.app", "new")
    try "changed".write(toFile: bad + "/Contents/Resources/words", atomically: true, encoding: .utf8)
    #expect(try run("/bin/zsh", [script, bad, installed]) != 0)
    #expect(words(installed) == "old")
    #expect(try run("/bin/zsh", [script, good, installed]) == 0)
    #expect(words(installed) == "new")
    // An install that broke off between the two moves is put right by the next one.
    try FileManager.default.moveItem(atPath: installed, toPath: root.path + "/.Test App-old.app")
    #expect(try run("/bin/zsh", [script, bad, installed]) != 0)
    #expect(words(installed) == "new")
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.hasPrefix(".") }.isEmpty)
}

/// Bug 28: while Claude cannot be reached, a warm-up that stalls is not started again and again.
@Test func aStalledWarmUpIsNotRepeated() async throws {
    let root = try folder(); defer { try? FileManager.default.removeItem(at: root) }
    let program = root.appendingPathComponent("claude").path, log = root.appendingPathComponent("starts").path
    try "#!/bin/sh\necho start >> '\(log)'\nread turn\nread more\n".write(toFile: program, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program)
    func starts() -> Int { ((try? String(contentsOfFile: log, encoding: .utf8)) ?? "").split(separator: "\n").count }
    let s = ClaudeSession(model: "claude-sonnet-5-6", quick: true, folder: root, program: program, patience: .milliseconds(100)); defer { s.stop() }
    s.warm()
    try await Task.sleep(for: .seconds(3.6))
    #expect(starts() == 1)
    // A real request that stalls says so, and warms up once for the next one.
    var error: String?
    do { for try await _ in s.lines(for: "t", picture: nil) {} } catch let e { error = e.localizedDescription }
    #expect(error?.contains("too long") == true)
    try await Task.sleep(for: .seconds(2.6))
    #expect(starts() == 3)
}
