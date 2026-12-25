import AppKit
import DiveCore
import Testing
@testable import Dive

// The engine itself, with a stand-in for the AI. No test here ever answers "yes", so nothing on this Mac is changed.

/// Cannot answer, as an AI that is offline.
private final class NoAnswer: Brain {
    func lines(for _: String, picture _: Glimpse?) -> AsyncThrowingStream<String, Error> { AsyncThrowingStream { $0.finish(throwing: BrainError("No answer in tests.")) } }
    func warm() {}
    func stop() {}
}

@MainActor @Suite(.serialized) struct EngineTests {
    private let engine: Engine
    init() {
        _ = NSApplication.shared
        engine = Engine(brain: NoAnswer())
        engine.asks = true; engine.instant = false
    }

    private func wait(_ seconds: Double = 4, _ done: () -> Bool) async {
        for _ in 0..<Int(seconds * 50) where !done() { try? await sleepMS(20) }
    }

    /// Finder always runs and is one of the apps that "quit" finds.
    private func ask() async { engine.handle("quit Finder", from: .now); await wait { engine.question != nil } }

    /// An open question, and a second request that waits behind it.
    private func askWithAnother() async throws -> Bool {
        let other = NSWorkspace.shared.runningApplications.first { app in
            app.activationPolicy == .regular && app.bundleIdentifier != "com.apple.finder" && app.localizedName.map { Apps().running($0) == app } == true
        }
        guard let name = other?.localizedName else { return false }
        engine.handle("quit Finder", from: .now); engine.handle("quit \(name)", from: .now)
        await wait { engine.question != nil }
        #expect(engine.rows.count == 2)
        return true
    }

    @Test func quittingAsksFirst() async {
        await ask()
        #expect(engine.question == "Quit Finder?")
        engine.reply(false); await wait { !engine.running }
        #expect(!engine.running); #expect(engine.question == nil)
    }

    /// Bug 3: "stop" at a question ends every request, not only the one that asks.
    @Test func stopAtAQuestionEndsEverything() async throws {
        for words in ["stop", "Okay, stop.", "Sthyra, stop please"] {
            guard try await askWithAnother() else { return }
            engine.handle(words, from: .now)
            #expect(engine.question == nil, "\(words)"); #expect(!engine.running, "\(words)")
            // Nor does the waiting one ask a moment later.
            try await sleepMS(200)
            #expect(engine.question == nil, "\(words)")
        }
    }

    @Test func escapeAtAQuestionEndsEverything() async throws {
        guard try await askWithAnother() else { return }
        engine.touched(escape: false)
        #expect(engine.question != nil)
        engine.touched(escape: true)
        #expect(engine.question == nil); #expect(!engine.running)
    }

    /// "No" is still only the answer, and two questions never overlap.
    @Test func noAnswersOnlyTheQuestion() async throws {
        guard try await askWithAnother() else { return }
        let first = engine.question
        engine.handle("no", from: .now)
        await wait { engine.question != nil && engine.question != first }
        #expect(engine.question != nil); #expect(engine.question != first); #expect(engine.running)
        engine.touched(escape: true)
        #expect(!engine.running)
    }

    /// Bug 18: turning hands-free on or off leaves running requests alone.
    @Test func switchingHandsFreeKeepsRequests() async {
        await ask()
        engine.setHandsFree(true, microphone: false)
        #expect(engine.running); #expect(engine.question == "Quit Finder?")
        engine.setHandsFree(false)
        #expect(engine.running); #expect(engine.question == "Quit Finder?")
        engine.touched(escape: true)
        #expect(!engine.running)
    }

    /// Bug 9: the last part of a sentence is not done when the part before it failed.
    @Test func theLastPartWaitsForTheOnesBefore() async throws {
        engine.instant = true; defer { engine.instant = false }
        // The first part is closed and starts, and fails, while the owner still says the rest.
        var failed: [String] = []
        engine.onEnded = { _, line, bad in if bad { failed.append(line) } }
        engine.partial("find the purple zebra and then", paused: false)
        engine.partial("find the purple zebra and then quit", paused: false)
        engine.partial("find the purple zebra and then quit Fin", paused: false)
        await wait { !failed.isEmpty }
        #expect(failed.count == 1); #expect(!engine.running)
        engine.handle("find the purple zebra and then quit Finder", from: .now)
        var asked = false
        await wait(3) { asked = asked || engine.question != nil; return !engine.running }
        #expect(!asked); #expect(engine.status.contains("the request before it failed"), "\(engine.status)")
        engine.stop()
    }
}
