import Foundation
import Testing
@testable import DiveCore

private let te = Spoken.language("te"), en = Spoken.language("en")
private func match(_ s: String, isApp: @escaping (String) -> Bool = { _ in false }) -> Local? { var r = Router(); r.isApp = isApp; return r.match(s, now: 0) }

// MARK: names by their sound

private let shelf = ["Photoshop", "Photos", "Photo Booth", "System Settings", "System Information", "Claude", "Clock", "After Effects", "Cinema 4D", "Media Encoder", "Mail", "Maps", "Music",
                     "Messages", "Calculator", "Calendar", "WhatsApp", "TextEdit", "InDesign", "Illustrator", "Notes", "News", "Finder", "Safari", "Terminal", "Freeform", "QuickTime Player", "Activity Monitor"]
private func heard(_ s: String) -> String? { SoundAlike.best(s, among: shelf.map { (SoundAlike.sounds($0), $0) }) }

@Test func misheardNamesFindTheirApp() {
    // What the speech models really wrote for these names in Indian voices.
    for (said, app) in [("father shop", "Photoshop"), ("photo shop", "Photoshop"), ("system sightings", "System Settings"), ("cloud", "Claude"), ("after refights", "After Effects"),
                        ("cinema for a day", "Cinema 4D"), ("text edit", "TextEdit"), ("whats app", "WhatsApp"), ("in design", "InDesign"), ("quick time player", "QuickTime Player")] {
        #expect(heard(said) == app, "\(said)")
    }
    for (said, app) in [("ఫోటోషాప్", "Photoshop"), ("సిస్టమ్ సెట్టింగ్స్", "System Settings"), ("ఆఫ్టర్ ఎఫెక్ట్స్", "After Effects"), ("క్లాడ్", "Claude"), ("వాట్సాప్", "WhatsApp"),
                        ("కాలిక్యులేటర్", "Calculator"), ("క్యాలెండర్", "Calendar"), ("నోట్స్", "Notes"), ("సినిమా ఫోర్ డి", "Cinema 4D"), ("ఫోటోస్", "Photos")] {
        #expect(heard(said) == app, "\(said)")
    }
}

@Test func otherWordsAreNotApps() {
    for said in ["the report", "my email", "email", "wikipedia", "presentation", "first link", "the file", "last message", "wifi settings", "youtube", "gmail", "new folder", "invoice", "the website",
                 "budget", "figma", "slack", "instagram", "word document", "sales report", "a song", "it", "that"] {
        #expect(heard(said) == nil, "\(said)")
    }
}

@Test func namesWithSmallWordsOpen() {
    let known: (String) -> Bool = { ["in design", "cinema for a day"].contains($0.lowercased()) }
    #expect(match("Open in design", isApp: known) == .steps([.open("in design")]))
    #expect(match("open cinema for a day.", isApp: known) == .steps([.open("cinema for a day")]))
    #expect(match("open in design") == nil, "an unknown name with such a word is for the AI")
    #expect(match("open notes and write hello", isApp: known) == nil)
    #expect(match("Open, Notes") == .steps([.open("Notes")]))
    #expect(match("Opened Notes") == .steps([.open("Notes")]))
}

// MARK: commands

@Test func teluguCommandsBecomeBuiltInOnes() {
    for said in ["Photoshop open cheyyi", "Photoshop open cheyi", "photoshop open chey", "Photoshop open చెయ్యి", "Photoshop open చేయి.", "Photoshop ni open cheyyandi", "please Photoshop open cheyyi",
                 "Photoshop app open cheyyava", "Photoshop launch cheyyi", "Photoshop start cheyyi", "Photoshop teruvu", "Photoshop తెరువు", "Photoshop ki vellu", "Photoshop కి వెళ్ళు"] {
        #expect(Telugu.command(said)?.lowercased() == "open photoshop", "\(said) gives \(Telugu.command(said) ?? "nil")")
    }
    for said in ["ఫోటోషాప్ ఓపెన్ చెయ్యి", "ఫోటోషాప్‌ని ఓపెన్ చేయండి", "ఫోటోషాప్ తెరువు", "ఓపెన్ ఫోటోషాప్", "కొంచెం ఫోటోషాప్ ఓపెన్ చేయవా"] {
        #expect(Telugu.command(said) == "open ఫోటోషాప్", "\(said) gives \(Telugu.command(said) ?? "nil")")
    }
    #expect(match("System settings open cheyyi") == .steps([.open("System settings")]))
    #expect(match("Notes open cheyyi") == match("open Notes"))
    #expect(match("scroll down cheyyi") == match("scroll down"))
    #expect(match("స్క్రోల్ డౌన్ చెయ్యి") == match("scroll down"))
    #expect(match("కిందకి scroll చెయ్యి") == match("scroll down"))
    #expect(match("copy cheyyi") == match("copy"))
    #expect(match("undo చెయ్యి") == match("undo"))
    #expect(match("volume penchu") == .media(.louder))
    #expect(match("వాల్యూమ్ పెంచు") == .media(.louder))
    #expect(match("volume తగ్గించు") == .media(.quieter))
    #expect(match("volume takkuva cheyyi") == .media(.quieter))
    #expect(match("window close cheyyi") == .closeWindow)
    #expect(match("కొత్త tab open చెయ్యి") == match("new tab"))
    #expect(match("Notes quit cheyyi") == .quit("Notes"))
}

@Test func longerOrOtherTeluguIsForTheAI() {
    for said in ["Photoshop open cheyyaku", "Photoshop open చేయకు", "Photoshop open chesi new file create cheyyi", "Chrome open chesi YouTube open cheyyi", "Chrome lo YouTube open cheyyi",
                 "ఈ రోజు వాతావరణం ఎలా ఉంది", "Ramesh ki message pampu", "invoice print cheyyi", "Notes close cheyyi", "cheyyi", "open"] {
        #expect(Telugu.command(said) == nil, "\(said) gives \(Telugu.command(said) ?? "")")
    }
    // English is never touched.
    for said in ["open Photoshop", "open the church app", "scroll down", "tell me a story", "go home", "turn the volume up", "open Notes and type hello", "what does ram do", "I want to go to po"] {
        #expect(Telugu.command(said) == nil, "\(said) gives \(Telugu.command(said) ?? "")")
    }
}

// MARK: words

@Test func teluguStopsYesAndNo() {
    for stop in ["ఆపు", "ఆపండి.", "ఆగు", "aapu", "Stop", "stop cheyyi", "cancel చెయ్యి", "స్టాప్", "ఆపు ఆపు", "వద్దు, ఆపు", "ఇక ఆపు"] { #expect(OpenTalk.kind(stop, words: te) == .stop, "\(stop)") }
    for go in ["Photoshop open cheyyi", "వద్దు", "music ఆపు", "timer ఆపు"] { #expect(OpenTalk.kind(go, words: te) != .stop, "\(go)") }
    #expect(OpenTalk.kind("వినడం ఆపు", words: te) == .off)
    for yes in ["అవును", "avunu", "చెయ్యి", "yes", "Yes."] { #expect(OpenTalk.approves(yes, words: te), "\(yes)") }
    for notYes in ["సరే", "వద్దు", "కాదు", "అవును కానీ తర్వాత", "ok"] { #expect(!OpenTalk.approves(notYes, words: te), "\(notYes)") }
    for no in ["వద్దు", "కాదు", "vaddu", "no", "ఆపు"] { #expect(OpenTalk.refuses(no, words: te), "\(no)") }
    #expect(!OpenTalk.refuses("అవును", words: te))
    // Someone who listens in English hears none of it.
    for word in ["ఆపు", "aapu", "chaalu"] { #expect(OpenTalk.kind(word, words: en) == .request, "\(word)") }
}

@Test func teluguSendsAndRiskyButtons() {
    for yes in ["Ramesh ki message pampu", "రమేష్‌కి message పంపు", "ఈ mail పంపించు", "mail send cheyyi", "mail send చెయ్యి"] { #expect(Safety.askedToSend(yes), "\(yes)") }
    for no in ["mail send cheyyaku", "mail send చేయకు", "mail send చేయొద్దు", "నాకు summary పంపు", "naku summary pampu", "రేపు పంపు", "mail draft చెయ్యి"] { #expect(!Safety.askedToSend(no), "\(no)") }
    for label in ["పంపు", "పంపించండి", "తొలగించు", "తొలగించండి", "చెల్లించండి", "కొనుగోలు చేయండి", "ఆర్డర్ చేయండి", "నిర్ధారించండి", "ఇన్‌స్టాల్ చేయండి", "లాగ్ అవుట్"] {
        guard case .confirm = Safety.check(.click(0), target: Target(role: "button", label: label), focus: nil, bundle: "com.apple.mail") else { Issue.record("\(label) should ask"); continue }
    }
    for label in ["సేవ్", "వెనుకకు", "వెతకండి", "తెరువు"] { #expect(Safety.check(.click(0), target: Target(role: "button", label: label), focus: nil, bundle: "com.apple.mail") == .allow, "\(label)") }
}

@Test func theAIHearsAboutTeluguOnlyThen() {
    func turn(_ code: String) -> String { Prompt.turn(app: "Finder", targets: [], request: "Notes open cheyyi", history: [], spoken: code) }
    #expect(turn("te").contains("Telugu mixed with English"))
    #expect(!turn("en").contains("Telugu") && !turn("cs").contains("Telugu"))
    #expect(turn("te").hasSuffix("\nRequest: Notes open cheyyi"))
}

// MARK: the speech service

private func text(_ r: URLRequest) -> String { String(decoding: r.httpBody ?? Data(), as: UTF8.self) }

@Test func hearingRequests() throws {
    let sound = [Float](repeating: 0.25, count: 1600)
    let s = try HearingWire.request(.sarvam, samples: sound, language: "te-IN", terms: ["Photoshop", "After Effects"], key: " secret-key-123 ", boundary: "b")
    #expect(s.url?.absoluteString == "https://api.sarvam.ai/speech-to-text" && s.httpMethod == "POST")
    #expect(s.value(forHTTPHeaderField: "api-subscription-key") == "secret-key-123")
    for part in ["name=\"model\"\r\n\r\nsaaras:v4\r\n", "name=\"mode\"\r\n\r\ncodemix\r\n", "name=\"language_code\"\r\n\r\nte-IN\r\n", "[\"Photoshop\",\"After Effects\"]", "filename=\"request.wav\""] { #expect(text(s).contains(part), "\(part)") }
    #expect(!text(s).contains("secret-key") && s.url?.query == nil, "the key only goes in its header")
    let e = try HearingWire.request(.elevenlabs, samples: sound, language: "te-IN", terms: ["Photoshop", "After Effects"], key: "k", boundary: "b")
    #expect(e.url?.absoluteString == "https://api.elevenlabs.io/v1/speech-to-text" && e.value(forHTTPHeaderField: "xi-api-key") == "k")
    for part in ["name=\"model_id\"\r\n\r\nscribe_v3\r\n", "name=\"language_code\"\r\n\r\nte\r\n", "name=\"keyterms\"\r\n\r\nPhotoshop\r\n", "name=\"keyterms\"\r\n\r\nAfter Effects\r\n", "name=\"tag_audio_events\"\r\n\r\nfalse"] { #expect(text(e).contains(part), "\(part)") }
    for service in HearingService.allCases {
        let simple = try HearingWire.request(service, samples: sound, language: "te-IN", terms: ["Photoshop"], key: "k", simple: true)
        #expect(!text(simple).contains("keyterms") && !text(simple).contains("secondary"))
        #expect(throws: VoiceError.self) { try HearingWire.request(service, samples: sound, language: "te-IN", terms: [], key: "  ") }
    }
}

@Test func hearingSoundAndNames() {
    let wav = [UInt8](HearingWire.wav([0, 1, -1, 2, .nan]))
    #expect(wav.count == 54 && String(decoding: wav[0..<4], as: UTF8.self) == "RIFF" && String(decoding: wav[8..<16], as: UTF8.self) == "WAVEfmt ")
    #expect(Array(wav[24..<28]) == [0x80, 0x3E, 0, 0] && Array(wav[40..<44]) == [10, 0, 0, 0])
    #expect(Array(wav[44...]) == [0, 0, 0xFF, 0x7F, 0x01, 0x80, 0xFF, 0x7F, 0, 0])
    let many = (0..<200).map { "App \($0)" }
    #expect(HearingWire.terms(many, for: .sarvam).count == 50 && HearingWire.terms(many, for: .elevenlabs).count == 100)
    #expect(HearingWire.terms(["Notes", "notes", "", "a b c d e f", "Bad<>[]\"", String(repeating: "x", count: 60)], for: .sarvam) == ["Notes", "Bad"])
}

@Test func hearingAnswersAndProblems() {
    #expect(HearingWire.words(.sarvam, Data(#"{"request_id":"1","transcript":" Photoshop open చెయ్యి ","language_code":"te-IN"}"#.utf8)) == "Photoshop open చెయ్యి")
    #expect(HearingWire.words(.elevenlabs, Data(#"{"language_code":"tel","text":"నోట్స్ ఓపెన్ చెయ్యి","words":[]}"#.utf8)) == "నోట్స్ ఓపెన్ చెయ్యి")
    #expect(HearingWire.words(.sarvam, Data(#"{"transcript":""}"#.utf8)) == "" && HearingWire.words(.sarvam, Data("<html>".utf8)) == nil)
    #expect(HearingWire.problem(.sarvam, status: 403, body: Data(), key: "k") == "Sarvam did not accept the key.")
    #expect(HearingWire.problem(.elevenlabs, status: 401, body: Data(#"{"detail":{"status":"quota_exceeded","message":"This request exceeds your quota."}}"#.utf8), key: "k").contains("no credit left"))
    #expect(HearingWire.problem(.sarvam, status: 402, body: Data(), key: "k").contains("no credit left"))
    let echoed = HearingWire.problem(.sarvam, status: 500, body: Data(#"{"error":{"message":"bad key secret-key-123456"}}"#.utf8), key: "secret-key-123456")
    #expect(!echoed.contains("secret-key-123456"))
    #expect(HearingWire.worthSimpler(422) && !HearingWire.worthSimpler(401))
}

@Test func hearingServiceChoice() {
    #expect(HearingService.saved(nil) == .sarvam)
    #expect(HearingService.saved(nil) { $0 == .elevenlabs } == .elevenlabs, "the one that already has a key")
    #expect(HearingService.saved(nil) { _ in true } == .sarvam)
    #expect(HearingService.saved("elevenlabs") { $0 == .sarvam } == .elevenlabs, "the owner's choice stays")
    #expect(HearingService.elevenlabs.host == VoiceProvider.elevenlabs.host, "one ElevenLabs key for both")
}

// MARK: replies

@Test func teluguReplies() throws {
    let e = try SpokenWire.elevenLabs(text: "Notes open చేశాను", voice: "abc", key: "k", language: "te-IN")
    #expect(text(e).contains("eleven_v4_turbo"))
    #expect(text(try SpokenWire.elevenLabs(text: "Done", voice: "abc", key: "k", language: "en-US")).contains("eleven_flash_v2_5"))
    let s = try SpokenWire.sarvam(text: "Notes open చేశాను", voice: "kavitha_te_conversation", language: "te-IN", speed: 1.2, key: "k")
    let body = try #require(JSONSerialization.jsonObject(with: s.httpBody ?? Data()) as? [String: Any])
    #expect(s.url?.absoluteString == "https://api.sarvam.ai/text-to-speech" && body["model"] as? String == "bulbul:v4-flash" && body["speech_sample_rate"] as? Int == 24000 && body["pace"] as? Double == 1.2)
    #expect(throws: VoiceError.self) { try SpokenWire.sarvam(text: "Hi", voice: "kavitha_te_conversation", language: "en-US", speed: 1, key: "k") }
    let wav = HearingWire.wav([0.5, -0.5])
    let sound = try #require(SpokenWire.sarvamSound(Data("{\"audios\":[\"\(wav.base64EncodedString())\"]}".utf8)))
    var pcm = PCMStream()
    #expect((pcm.push(sound) + pcm.finish()).count == 2)
    #expect(SpokenWire.sarvamSound(Data("{}".utf8)) == nil)
    let saved = SpokenReplies(when: .always, voice: .sarvam(voice: "kavitha_te_conversation"))
    #expect(SpokenReplies.decode(saved.encoded()) == saved)
    #expect(saved.voice.effective(privateMode: true) == .system(nil), "private mode keeps the text here")
    #expect(ProgressLine.text(0, request: "x", language: "te-IN") != ProgressLine.text(0, request: "x", language: "en-US"))
}
