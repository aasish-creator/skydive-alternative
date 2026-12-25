import AppKit
import DiveCore
import SwiftUI

enum SpokenSettingsLinks {
    /// Accessibility > Read & Speak (Spoken Content on older macOS), where Premium voices download for free.
    static let spokenContent = URL(string: "x-apple.systempreferences:com.apple.preference.universalaccess?SpokenContent")!
    /// Kokoro-FastAPI's defaults, filled in when the owner picks "Own server".
    static let kokoro = SpokenVoice.server(address: "http://localhost:8880/v1", model: "kokoro", voice: "af_heart")
}

/// "Spoken replies" on the Listening page: when Sthyra speaks its answers, the voice, and the speed.
/// The connected voice conversation above it keeps its own voice.
struct SpokenRepliesSettings<M: DiveModel>: View {
    @ObservedObject var engine: M
    @ObservedObject var speaker: Speaker
    @State private var key = ""
    @State private var hasKey = false
    @State private var keyLine: String?

    init(engine: M) { self.engine = engine; speaker = engine.speaker }


    private enum Pick: Hashable { case auto, system(String), elevenlabs, sarvam, server }

    private var settings: SpokenReplies { speaker.settings }
    private var language: String { engine.language.id }
    private var ranked: [SystemVoice] { VoiceRanking.ranked(speaker.systemVoices, language: language) }
    private var automatic: SystemVoice? { VoiceRanking.automatic(speaker.systemVoices, language: language) }
    private var blocked: Bool { speaker.privateMode && settings.voice.sendsText }

    private func name(_ pick: Pick) -> String {
        switch pick {
        case .auto: "Automatic\(automatic.map { " (\($0.name))" } ?? "")"
        case .system(let id): ranked.first { $0.id == id }?.label ?? id
        case .elevenlabs: "ElevenLabs"
        case .sarvam: "Sarvam"
        case .server: "Own server"
        }
    }

    private var pick: Binding<Pick> {
        Binding(get: {
            switch settings.voice {
            case .system(let id): if let id, ranked.contains(where: { $0.id == id }) { .system(id) } else { .auto }
            case .elevenlabs: .elevenlabs
            case .sarvam: .sarvam
            case .server: .server
            }
        }, set: { p in
            let before = settings.voice.kind
            switch p {
            case .auto: speaker.settings.voice = .system(nil)
            case .system(let id): speaker.settings.voice = .system(id)
            case .elevenlabs: if before != .elevenlabs { speaker.settings.voice = .elevenlabs(voice: "") }
            case .sarvam: if before != .sarvam { speaker.settings.voice = .sarvam(voice: SpokenWire.sarvamVoices[0].id) }
            case .server: if before != .server { speaker.settings.voice = SpokenSettingsLinks.kokoro }
            }
            if settings.voice.kind != before { key = ""; keyLine = nil; speaker.cloudVoices = []; speaker.listLine = nil; checkKey() }
        })
    }

    private var footer: String? {
        var lines: [String] = []
        if settings.voice.sendsText { lines.append("The text Sthyra speaks goes to \(settings.voice.company).") }
        if blocked { lines.append("Private mode is on, so the Mac voice speaks instead.") }
        if settings.voice.kind == .server, !settings.voice.sendsText { lines.append("A server at localhost keeps the text on this Mac.") }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SettingsSection("Spoken replies", footer: settings.when == .off ? nil : footer) {
                SettingRow("Speak replies", symbol: "speaker.wave.2.fill", detail: whenDetail) {
                    Segments("Speak replies", SpokenReplies.When.allCases, selection: $speaker.settings.when) { $0.title }
                }
                if settings.when != .off {
                    RowDivider()
                    SettingRow("Voice", symbol: "person.wave.2.fill", detail: voiceDetail) {
                        PopUp("Voice", current: name(pick.wrappedValue), selection: pick) {
                            Text(name(.auto)).tag(Pick.auto)
                            Divider()
                            ForEach(ranked) { Text($0.label).tag(Pick.system($0.id)) }
                            Divider()
                            Text(name(.elevenlabs)).tag(Pick.elevenlabs)
                            if engine.language.online || settings.voice.kind == .sarvam { Text(name(.sarvam)).tag(Pick.sarvam) }
                            Text(name(.server)).tag(Pick.server)
                        }
                    }
                    cloudFields
                    RowDivider()
                    SettingRow("Speed", symbol: "gauge.with.dots.needle.67percent") {
                        Segments("Speed", SpokenReplies.Speed.allCases, selection: $speaker.settings.speed) { $0.title }
                    }
                    RowDivider()
                    SettingRow("Sample", symbol: "play.fill", detail: "One short line in this voice.") {
                        Button(speaker.isSpeaking ? "Stop" : "Play Sample") { speaker.isSpeaking ? speaker.stop() : speaker.preview() }
                    }
                    RowDivider()
                    SettingRow("Talk while it works", symbol: "ellipsis.bubble.fill", detail: "A short line such as “On it” when a request takes longer.") {
                        Toggle("Talk while it works", isOn: $speaker.settings.progress)
                    }
                    if settings.voice.kind == .system { systemExtras }
                }
            }
            if settings.when != .off, let problem = speaker.problem {
                Notice(text: "The last reply used the Mac voice. \(problem)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { checkKey() }
    }

    private var whenDetail: String {
        switch settings.when {
        case .off: "Shows answers without speaking."
        case .handsFree: "Out loud in hands-free."
        case .always: "Out loud every time."
        }
    }

    private var voiceDetail: String {
        switch settings.voice {
        case .system: return "A voice on this Mac."
        case .elevenlabs: return blocked ? "Private mode: the Mac voice speaks." : "Your ElevenLabs voices, including cloned ones."
        case .sarvam: return blocked ? "Private mode: the Mac voice speaks." : "Speaks Telugu mixed with English."
        case .server(let address, _, _):
            if blocked { return "Private mode: the Mac voice speaks." }
            return SpokenWire.isThisMac(address) ? "A speech server on this Mac, such as Kokoro." : "A server with the OpenAI speech format."
        }
    }

    // MARK: macOS voices

    @ViewBuilder private var systemExtras: some View {
        if speaker.personal == .ask {
            RowDivider()
            SettingRow("Personal Voice", symbol: "person.crop.circle.fill", detail: "Let Sthyra speak in the voice you made on this Mac.") {
                Button("Allow") { speaker.allowPersonalVoice() }
            }
        }
        if VoiceRanking.onlyBasic(speaker.systemVoices, language: language) {
            RowDivider()
            SettingRow("Better voices", symbol: "arrow.down.circle.fill",
                       detail: "Only basic voices are installed. Premium voices are free in System Settings > Accessibility > Read & Speak > System voice > Manage Voices.") {
                Button("Open Settings") { NSWorkspace.shared.open(SpokenSettingsLinks.spokenContent) }
            }
        }
    }

    // MARK: cloud voices

    @ViewBuilder private var cloudFields: some View {
        switch settings.voice {
        case .elevenlabs(let id):
            RowDivider()
            field("Voice") {
                if !speaker.cloudVoices.isEmpty {
                    let listed = speaker.cloudVoices.first { $0.id == id }?.label
                    PopUp("Voice", current: listed ?? (id.isEmpty ? "Choose" : id), selection: Binding(get: { id }, set: { speaker.settings.voice = .elevenlabs(voice: $0) })) {
                        if listed == nil { Text(id.isEmpty ? "Choose" : id).tag(id) }
                        ForEach(speaker.cloudVoices) { Text($0.label).tag($0.id) }
                    }
                }
                Field("Voice ID", text: Binding(get: { id }, set: { speaker.settings.voice = .elevenlabs(voice: $0.trimmed) }), hint: "Paste a voice ID")
                Button("Load") { speaker.loadCloudVoices() }
            }
            listLine
            RowDivider()
            keyField("ElevenLabs API key", prompt: hasKey ? "Saved, also used by Voice" : "ElevenLabs API key", host: VoiceProvider.elevenlabs.host)
        case .sarvam(let id):
            RowDivider()
            field("Voice") {
                PopUp("Voice", current: SpokenWire.sarvamVoices.first { $0.id == id }?.name ?? id, selection: Binding(get: { id }, set: { speaker.settings.voice = .sarvam(voice: $0) })) {
                    ForEach(SpokenWire.sarvamVoices) { Text($0.name).tag($0.id) }
                }
                Spacer(minLength: 0)
            }
            RowDivider()
            keyField("Sarvam API key", prompt: hasKey ? "Saved, also used by Language" : "Sarvam API key", host: SpokenWire.sarvamHost)
        case let .server(address, model, name):
            RowDivider()
            field("Address") {
                Field("Address", text: Binding(get: { address }, set: { speaker.settings.voice = .server(address: $0.trimmed, model: model, voice: name) }), hint: "http://localhost:8880/v1")
            }
            RowDivider()
            field("Model") {
                Field("Model", text: Binding(get: { model }, set: { speaker.settings.voice = .server(address: address, model: $0.trimmed, voice: name) }), hint: "kokoro")
            }
            RowDivider()
            field("Voice") {
                Field("Voice", text: Binding(get: { name }, set: { speaker.settings.voice = .server(address: address, model: model, voice: $0.trimmed) }), hint: "af_heart")
                if !speaker.cloudVoices.isEmpty {
                    SoftMenu("Choose") {
                        ForEach(speaker.cloudVoices) { v in Button(v.label) { speaker.settings.voice = .server(address: address, model: model, voice: v.id) } }
                    }
                }
                Button("Load") { speaker.loadCloudVoices() }
            }
            listLine
            RowDivider()
            keyField("API key", prompt: hasKey ? "Saved. Empty keeps it" : "Optional", host: SpokenWire.keyName(address))
        case .system:
            EmptyView()
        }
    }

    @ViewBuilder private var listLine: some View {
        if let line = speaker.listLine {
            Text(line).font(.rowDetail).foregroundStyle(Color.quiet).padding(.leading, FieldRow<EmptyView>.inset).padding(.trailing, Space.l).padding(.bottom, Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func keyField(_ label: String, prompt: String, host: String?) -> some View {
        field("API key") {
            Field(label, secret: $key, hint: prompt)
            if !key.isEmpty {
                Button("Save") {
                    guard let host else { keyLine = "Type a valid address first."; return }
                    do { try KeyStore.save(key.trimmed, for: host); key = ""; keyLine = "Saved in the keychain."; checkKey() } catch { keyLine = error.localizedDescription }
                }
            } else if let keyLine {
                Text(keyLine).font(.rowDetail).foregroundStyle(Color.quiet).fixedSize()
            }
        }
    }

    /// Read from the keychain only when the kind changes or a key is saved. --render-ui pictures never read it.
    private func checkKey() {
        guard !speaker.previewOnly else { hasKey = false; return }
        switch settings.voice {
        case .elevenlabs: hasKey = engine.voiceKeySaved(.elevenlabs)
        case .server(let address, _, _): hasKey = SpokenWire.keyName(address).flatMap { KeyStore.read($0) }.map { !$0.isEmpty } ?? false
        case .sarvam: hasKey = KeyStore.read(SpokenWire.sarvamHost)?.isEmpty == false
        case .system: hasKey = false
        }
    }

    /// A labelled line inside the group, like the Voice connector's fields.
    private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        FieldRow(label, content: content)
    }
}
