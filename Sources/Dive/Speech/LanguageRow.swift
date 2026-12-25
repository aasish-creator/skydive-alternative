import AppKit
import DiveCore
import Speech
import SwiftUI

/// Whether macOS can dictate a language on this Mac, without a server.
/// macOS has on-device dictation for many languages, but only English comes installed.
/// The others arrive once they are added under System Settings > Keyboard > Dictation.
enum AppleSpeech {
    static func hearsOnDevice(_ language: SpeechLanguage) -> Bool { hearsOnDevice(language.id) }
    static func hearsOnDevice(_ id: String) -> Bool {
        SFSpeechRecognizer(locale: Locale(identifier: id))?.supportsOnDeviceRecognition ?? false
    }
    static let dictationSettings = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!
}

/// The language picker, with what the chosen language still needs on this Mac.
struct LanguageRow<M: DiveModel>: View {
    @ObservedObject var engine: M
    var body: some View {
        let language = engine.language
        SettingRow("Language", symbol: "globe",
                   detail: language.online ? "Speak Telugu, English or both in one sentence." : "Sthyra listens in \(language.name). Its own speech runs on this Mac.") {
            PopUp("Language", current: language.name, selection: Binding(get: { engine.language }, set: { engine.setLanguage($0) })) {
                ForEach(SpeechLanguage.all) { Text($0.name).tag($0) }
            }
        }
        if language.online {
            RowDivider()
            HearingRows(engine: engine)
        } else if !AppleSpeech.hearsOnDevice(language) {
            RowDivider()
            SettingRow("Dictation language", symbol: "keyboard",
                       detail: "Add \(language.name) under System Settings > Keyboard > Dictation for live words while you talk. Until then, Parakeet writes your request when you let go of \(engine.talkKey.shortcut.short).") {
                Button("Open Settings") { NSWorkspace.shared.open(AppleSpeech.dictationSettings) }
            }
        }
    }
}

/// The speech service that hears Telugu, and its key.
private struct HearingRows<M: DiveModel>: View {
    @ObservedObject var engine: M
    @State private var service = HearingService.sarvam
    @State private var key = ""
    @State private var hasKey = false
    @State private var line: String?
    private var preview: Bool { engine.speaker.previewOnly }

    var body: some View {
        SettingRow("Heard by", symbol: "waveform", detail: "\(service.company) gets the sound while you hold \(engine.talkKey.shortcut.short), and the names of your apps.") {
            Segments("Heard by", HearingService.allCases, selection: Binding(get: { service }, set: { pick($0) })) { $0.company }
        }
        RowDivider()
        FieldRow("API key") {
            Field("\(service.company) API key", secret: $key, hint: hasKey ? "Saved. Empty keeps it" : "\(service.company) API key")
            if !key.isEmpty {
                Button("Save") { save() }
            } else if let line {
                Text(line).font(.rowDetail).foregroundStyle(Color.quiet).fixedSize()
            } else if !hasKey {
                Button("Get a Key") { NSWorkspace.shared.open(service.keyPage) }
            }
        }
        .onAppear { if !preview { service = CloudEar.service; check() } }
    }

    private func pick(_ new: HearingService) {
        service = new; key = ""; line = nil
        if !preview { CloudEar.service = new; check(); engine.noticeHearing() }
    }
    private func check() { hasKey = KeyStore.read(service.host)?.isEmpty == false }
    private func save() {
        do {
            try KeyStore.save(key.trimmed, for: service.host)
            // The service shown is the one that listens from now on.
            CloudEar.service = service
            key = ""; line = "Saved in the keychain."; check(); engine.noticeHearing()
        } catch { line = error.localizedDescription }
    }
}
