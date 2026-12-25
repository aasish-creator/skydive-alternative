import AVFoundation
import DiveCore
import Foundation

/// Writes the final words of a held request. Parakeet does it on this Mac, CloudEar with a speech service.
@MainActor protocol FinalEar: AnyObject {
    /// For the log: which engine produced the words.
    var name: String { get }
    /// It can write words by itself, so it also works when macOS cannot dictate the language.
    var worksAlone: Bool { get }
    /// The sound leaves this Mac. Then a press without any speech is not sent.
    var leavesMac: Bool { get }
    /// Why it cannot listen at all right now, such as a missing key.
    var blocked: String? { get }
    /// Why the last `finish` gave nil, when the owner should know.
    var problem: String? { get }
    /// How long the owner may wait for the words after letting the key go, in ms.
    var patience: Int { get }
    func begin()
    func append(_ buffer: AVAudioPCMBuffer)
    func finish() async -> String?
    func giveUp()
}

extension Parakeet: FinalEar {
    var name: String { "parakeet" }
    var worksAlone: Bool { Self.installed }
    var leavesMac: Bool { false }
    var blocked: String? { nil }
    var problem: String? { nil }
    var patience: Int { 2500 }
}

/// Telugu mixed with English, heard by Sarvam or ElevenLabs with the owner's own key.
/// Only the sound between key down and key up is sent, once, after the key is up. It is never saved on this Mac.
/// Never logs the words, the sound or the key.
@MainActor final class CloudEar: FinalEar {
    let name = "cloud", worksAlone = true, leavesMac = true, patience = 9500
    private(set) var problem: String?
    /// The names of the apps, most used first.
    var terms: () -> [String] = { [] }
    var language = SpeechLanguage.telugu.id

    private let net: URLSession, key: (HearingService) -> String?, chosen: () -> HearingService
    /// The defaults are for real use. Tests give their own, so no test reads the keychain or the internet.
    init(net: URLSession = CloudEar.session, key: @escaping (HearingService) -> String? = { KeyStore.read($0.host) }, service: @escaping () -> HearingService = { CloudEar.service }) {
        self.net = net; self.key = key; chosen = service
    }
    private nonisolated static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8; c.timeoutIntervalForResource = 9
        c.urlCache = nil; c.httpCookieStorage = nil
        return URLSession(configuration: c, delegate: SameServer(), delegateQueue: nil)
    }()
    private var resampler = Mono16(), samples: [Float] = []
    private var full = false, task: Task<String?, Never>?, warmed = Date.distantPast

    nonisolated static var service: HearingService {
        get { .saved(UserDefaults.standard.string(forKey: HearingService.key)) { KeyStore.read($0.host)?.isEmpty == false } }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: HearingService.key) }
    }

    var blocked: String? {
        if Privacy.current { return "Private mode keeps your voice on this Mac, and nothing here hears Telugu. Turn it off, or pick English under Listening." }
        let service = chosen()
        return key(service)?.isEmpty ?? true ? "To hear Telugu, paste your \(service.company) key under Listening > Language." : nil
    }

    func begin() {
        giveUp()
        samples.removeAll(keepingCapacity: true); resampler = Mono16()
        full = false; problem = nil
        // Opens the connection while the owner talks, so the words come back sooner. Nothing is sent but the address.
        guard blocked == nil, warmed.timeIntervalSinceNow < -45, let url = URL(string: "https://\(chosen().host)/") else { return }
        warmed = Date()
        var r = URLRequest(url: url); r.httpMethod = "HEAD"
        net.dataTask(with: r).resume()
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard !full, let more = resampler.convert(buffer) else { return }
        guard Double(samples.count + more.count) < chosen().longest * Double(HearingWire.rate) else { full = true; return }
        samples += more
    }

    func finish() async -> String? {
        let heard = samples
        samples.removeAll(keepingCapacity: true)
        if full { problem = "That was longer than \(Int(chosen().longest)) seconds. Say it in shorter parts."; return nil }
        return await hear(heard)
    }

    func hear(_ samples: [Float]) async -> String? {
        if let blocked { problem = blocked; return nil }
        guard samples.count > 3200 else { return "" }
        let service = chosen(), key = key(service) ?? "", names = terms(), language = language, net = net
        let work = Task<String?, Never> { [weak self] in
            var why = "\(service.company) sent no words."
            for simple in [false, true] {
                do {
                    let request = try HearingWire.request(service, samples: samples, language: language, terms: names, key: key, simple: simple)
                    let (data, response) = try await net.data(for: request)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    if (200..<300).contains(status), let words = HearingWire.words(service, data) { return words }
                    why = HearingWire.problem(service, status: status, body: data, key: key)
                    if !HearingWire.worthSimpler(status) { break }
                } catch let e as URLError {
                    if e.code == .cancelled { return nil }
                    why = [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed].contains(e.code)
                        ? "Hearing Telugu needs the internet, and this Mac is offline." : e.code == .timedOut ? "\(service.company) did not answer in time. Say it again." : "\(service.company) could not be reached."
                    break
                } catch { why = error.localizedDescription; break }
            }
            if !Task.isCancelled { self?.problem = why }
            return nil
        }
        task = work
        return await work.value
    }

    func giveUp() { task?.cancel(); task = nil }
}
