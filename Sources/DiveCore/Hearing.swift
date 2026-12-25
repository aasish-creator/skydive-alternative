import Foundation

/// A speech service that writes the final words of a request, for languages no model on this Mac hears, such as Telugu mixed
/// with English. It gets the sound of one held request and the names of the installed apps, and nothing else.
/// Pure: no audio and no network, so every rule here has a test.
public enum HearingService: String, CaseIterable, Sendable {
    case sarvam, elevenlabs

    public var company: String { self == .sarvam ? "Sarvam" : "ElevenLabs" }
    /// The server, and the keychain name of its key. ElevenLabs shares its key with Voice and Spoken replies.
    public var host: String { self == .sarvam ? "api.sarvam.ai" : "api.elevenlabs.io" }
    /// Where the owner makes a key.
    public var keyPage: URL { URL(string: self == .sarvam ? "https://indus.sarvam.ai/key-management" : "https://elevenlabs.io/app/developers/api-keys")! }
    /// Seconds of sound in one request. Sarvam takes 30.
    public var longest: Double { self == .sarvam ? 29 : 45 }

    public static let key = "hearingService"
    /// The saved choice. Before the owner picks one: the service that already has a key, else Sarvam.
    public static func saved(_ stored: String?, hasKey: (HearingService) -> Bool = { _ in false }) -> HearingService {
        stored.flatMap(HearingService.init) ?? (hasKey(.sarvam) || !hasKey(.elevenlabs) ? .sarvam : .elevenlabs)
    }
}

public enum HearingWire {
    public static let rate = 16000

    /// One 16-bit mono WAV file.
    public static func wav(_ samples: [Float]) -> Data {
        let body = pcm(samples)
        var d = Data()
        func text(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func number<T: FixedWidthInteger>(_ n: T) { withUnsafeBytes(of: n.littleEndian) { d.append(contentsOf: $0) } }
        text("RIFF"); number(UInt32(36 + body.count)); text("WAVEfmt ")
        number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(rate)); number(UInt32(rate * 2)); number(UInt16(2)); number(UInt16(16))
        text("data"); number(UInt32(body.count)); d.append(body)
        return d
    }

    static func pcm(_ samples: [Float]) -> Data {
        var out = Data(capacity: samples.count * 2)
        for s in samples { withUnsafeBytes(of: Int16(max(-1, min(1, s.isFinite ? s : 0)) * 32767).littleEndian) { out.append(contentsOf: $0) } }
        return out
    }

    /// The app names the service should expect, in its own limits. Sarvam takes 50, ElevenLabs charges more above 100.
    public static func terms(_ names: [String], for service: HearingService) -> [String] {
        var seen = Set<String>()
        return names.map { $0.filter { !"<>{}[]\\\"".contains($0) }.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count <= 50 && $0.split(separator: " ").count <= 5 && seen.insert($0.lowercased()).inserted }
            .prefix(service == .sarvam ? 50 : 100).map { $0 }
    }

    /// `simple` leaves out everything optional, for a second try when the service refused the first.
    public static func request(_ service: HearingService, samples: [Float], language: String, terms names: [String], key: String, simple: Bool = false, boundary: String = "dive-\(UUID().uuidString)") throws -> URLRequest {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw VoiceError("Paste your \(service.company) API key under Listening > Language first.") }
        let names = simple ? [] : terms(names, for: service)
        var fields: [(String, String)], path: String, header: String
        switch service {
        case .sarvam:
            // codemix writes English words in English letters and the rest in the language's own script.
            (path, header) = ("/speech-to-text", "api-subscription-key")
            fields = [("model", "saaras:v4"), ("mode", "codemix"), ("language_code", language)]
            if !names.isEmpty, let list = try? JSONEncoder().encode(names) { fields.append(("keyterms", String(decoding: list, as: UTF8.self))) }
        case .elevenlabs:
            (path, header) = ("/v1/speech-to-text", "xi-api-key")
            fields = [("model_id", "scribe_v3"), ("language_code", String(language.prefix { $0 != "-" })), ("tag_audio_events", "false")]
            if !simple { fields.append(("secondary_language_codes", "en")) }
            fields += names.map { ("keyterms", $0) }
        }
        var body = Data()
        func add(_ s: String) { body.append(contentsOf: Array(s.utf8)) }
        for (name, value) in fields { add("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n") }
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"request.wav\"\r\nContent-Type: audio/wav\r\n\r\n")
        body.append(wav(samples))
        add("\r\n--\(boundary)--\r\n")
        var r = URLRequest(url: URL(string: "https://\(service.host)\(path)")!)
        r.httpMethod = "POST"
        r.setValue(key, forHTTPHeaderField: header)
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        r.httpBody = body
        return r
    }

    /// The words in the answer. "" means it heard none, nil that this is not an answer.
    public static func words(_ service: HearingService, _ data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = obj[service == .sarvam ? "transcript" : "text"] as? String else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Why there are no words, in Sthyra's words. The service's own text shows only without the key, and short.
    public static func problem(_ service: HearingService, status: Int, body: Data, key: String?) -> String {
        if (200..<300).contains(status) { return "\(service.company) sent no words." }
        let said = (SpokenWire.message(body) ?? "").lowercased()
        if status == 402 || said.contains("quota") || said.contains("credit") { return "\(service.company) says the account has no credit left." }
        if status == 404 { return "\(service.company) changed its address. Sthyra needs an update." }
        return SpokenWire.problem(status: status, contentType: nil, body: body, company: service.company, key: key) ?? "\(service.company) sent no words."
    }

    /// The service did not accept a part of the request, so the plain form may still work.
    public static func worthSimpler(_ status: Int) -> Bool { status == 400 || status == 422 }
}
