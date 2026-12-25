import AVFoundation
import DiveCore
import Foundation
import Testing
@testable import Dive

/// Answers the speech service's requests, so no test reaches the internet or the keychain.
private final class Stub: URLProtocol {
    nonisolated(unsafe) static var answers: [(Int, String)] = []
    nonisolated(unsafe) static var bodies: [String] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard request.httpMethod == "POST" else { client?.urlProtocol(self, didFailWithError: URLError(.cancelled)); return }
        var body = Data()
        if let s = request.httpBodyStream {
            s.open(); defer { s.close() }
            var bytes = [UInt8](repeating: 0, count: 65536)
            while case let n = s.read(&bytes, maxLength: bytes.count), n > 0 { body.append(contentsOf: bytes[0..<n]) }
        }
        Self.bodies.append(String(decoding: body, as: UTF8.self))
        guard !Self.answers.isEmpty else { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        let (status, text) = Self.answers.removeFirst()
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8)); client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor private final class FakeEar: FinalEar {
    let name = "cloud", worksAlone = true, leavesMac = true, patience = 2000
    var blocked: String?, problem: String?, words: String?, asked = 0
    func begin() {}
    func append(_ buffer: AVAudioPCMBuffer) {}
    func finish() async -> String? { asked += 1; return words }
    func giveUp() {}
}

@Suite(.serialized) @MainActor struct CloudEarTests {
    private func ear(_ answers: [(Int, String)], key: String? = "secret-key") -> CloudEar {
        Stub.answers = answers; Stub.bodies = []
        let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [Stub.self]
        let e = CloudEar(net: URLSession(configuration: c), key: { _ in key }, service: { .sarvam })
        e.terms = { ["Photoshop"] }
        return e
    }
    private let sound = [Float](repeating: 0.2, count: 16000)

    @Test func givesTheWords() async {
        let e = ear([(200, #"{"transcript":"Photoshop open చెయ్యి"}"#)])
        #expect(await e.hear(sound) == "Photoshop open చెయ్యి")
        #expect(e.problem == nil && Stub.bodies.count == 1 && Stub.bodies[0].contains("Photoshop"))
    }

    @Test func triesOnceMoreInThePlainForm() async {
        let e = ear([(422, #"{"error":{"message":"keyterms"}}"#), (200, #"{"transcript":"Notes open cheyyi"}"#)])
        #expect(await e.hear(sound) == "Notes open cheyyi")
        #expect(Stub.bodies.count == 2 && Stub.bodies[0].contains("keyterms") && !Stub.bodies[1].contains("keyterms"))
    }

    @Test func saysWhatIsWrong() async {
        var e = ear([(403, "{}")])
        #expect(await e.hear(sound) == nil && e.problem == "Sarvam did not accept the key.")
        #expect(Stub.bodies.count == 1, "a wrong key is not tried twice")
        e = ear([])
        #expect(await e.hear(sound) == nil && e.problem?.contains("offline") == true)
        e = ear([(200, "{}")], key: nil)
        #expect(e.blocked?.contains("Sarvam key") == true)
        #expect(await e.hear(sound) == nil && Stub.bodies.isEmpty, "nothing is sent without a key")
    }

    @Test func tooLongIsNotSent() async {
        let e = ear([(200, #"{"transcript":"x"}"#)])
        let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 160_000)!
        buffer.frameLength = 160_000
        e.begin()
        for _ in 0..<4 { e.append(buffer) }
        #expect(await e.finish() == nil && e.problem?.contains("shorter") == true && Stub.bodies.isEmpty)
    }

    // MARK: with the held key

    private struct Outcome { var phrase: String?, error: String?, asked = 0 }
    private func hold(_ ear: FakeEar, loud: Bool) async throws -> Outcome {
        let voice = Voice(); voice.ear = ear
        var out = Outcome()
        voice.onPhrase = { words, _ in out.phrase = words }
        voice.onError = { out.error = $0 }
        var over = false
        voice.onHoldFinished = { over = true }
        let feed = voice.startReplay(holdToTalk: true) { report in HeardLater { report($0, 0) } }
        let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
        for i in 0..<60 {
            let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 160)!
            b.frameLength = 160
            for n in 0..<160 { b.floatChannelData![0][n] = loud && i > 10 ? 0.4 * sin(Float(i * 160 + n) * 0.08) : 0 }
            try feed(#require(SpeechBlock(b, time: Double(i) * 0.01)))
        }
        voice.finishHold()
        for _ in 0..<200 where !over && out.error == nil { try await sleepMS(5) }
        out.asked = ear.asked
        return out
    }

    @Test func heldWordsArrive() async throws {
        let e = FakeEar(); e.words = "Photoshop open cheyyi"
        let out = try await hold(e, loud: true)
        #expect(out.phrase == "Photoshop open cheyyi" && out.error == nil)
    }

    @Test func silenceIsNeverSent() async throws {
        let e = FakeEar(); e.words = "made up"
        let out = try await hold(e, loud: false)
        #expect(out.phrase == nil && out.error == nil && out.asked == 0)
    }

    @Test func aFailureIsShownNotSwallowed() async throws {
        let e = FakeEar(); e.problem = "Sarvam did not accept the key."
        let out = try await hold(e, loud: true)
        #expect(out.phrase == nil && out.error == "Sarvam did not accept the key.")
    }

    @Test func aMissingKeyIsSaidAtOnce() {
        let e = FakeEar(); e.blocked = "Paste your key."
        let voice = Voice(); voice.ear = e; voice.locale = "te-IN"
        var said: String?
        voice.onError = { said = $0 }
        voice.start(holdToTalk: true)
        #expect(said == "Paste your key." && e.asked == 0)
    }
}
