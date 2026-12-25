import DiveCore
import SwiftUI

/// The "Voice" setting on the Listening page: Sthyra's own speech (default), or a speech-to-speech model
/// the owner connects with their own key.
struct VoiceSettings<M: DiveModel>: View {
    @ObservedObject var engine: M
    @ObservedObject private var link = VoiceLink.shared
    @State private var draft = VoiceChoice.saved
    @State private var saved = VoiceChoice.saved
    @State private var key = ""
    @State private var message = ""

    /// Read from the keychain only when the provider changes or a key is saved.
    @State private var hasKey = false
    private func checkKey() { hasKey = engine.voiceKeySaved(draft.provider) }

    private var footer: String {
        var lines = [draft.provider == .local && engine.language.online ? "The company under Language turns your speech into text. Sthyra speaks its own answers." : VoiceTools.privacyNote(draft.provider)]
        if draft.provider != .local { lines.append("Holding \(engine.talkKey.shortcut.short) still uses Sthyra's own speech. Voice requests always ask before risky steps.") }
        if draft.provider == .elevenlabs { lines.append("The agent needs Sthyra's four client tools. See docs/VOICE.md.") }
        return lines.joined(separator: " ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SettingsSection("Voice", footer: footer) {
                SettingRow("Voice", symbol: "person.wave.2.fill",
                           detail: draft.provider == .local ? "Sthyra hears you and answers." : "Talk with a voice model that uses Sthyra for you.",
                           badge: draft.provider == .local ? nil : "Beta") {
                    PopUp("Voice", current: name(draft.provider), selection: $draft.provider) {
                        ForEach(VoiceProvider.allCases, id: \.self) { Text(name($0)).tag($0) }
                    }
                }
                if draft.provider != .local {
                    RowDivider()
                    field(draft.provider == .elevenlabs ? "Agent ID" : "Model") {
                        if draft.provider == .elevenlabs {
                            Field("Agent ID", text: $draft.agent, hint: "Your ElevenLabs agent")
                        } else {
                            Field("Model", text: $draft.model, hint: draft.provider.defaultModel)
                        }
                    }
                    RowDivider()
                    field("API key") { Field(keyLabel, secret: $key, hint: keyPrompt) }
                }
            }
            HStack(spacing: Space.m) {
                if let line = [link.state, message].first(where: { !$0.isEmpty }) {
                    Text(line).font(.rowDetail).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if draft != saved || !key.isEmpty {
                    Button("Save") { save() }.buttonStyle(MainButton())
                } else if draft.provider != .local {
                    Button(link.live ? "End Conversation" : "Start Talking") { engine.toggleVoice() }
                        .buttonStyle(MainButton(tint: link.live ? .halt : nil))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: draft.provider) { _ in key = ""; message = ""; checkKey() }
        .onAppear { checkKey() }
    }

    private func name(_ provider: VoiceProvider) -> String { provider == .local ? "Sthyra (default)" : provider.title }

    /// A labelled line inside the group.
    private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        FieldRow(label, content: content)
    }

    private var keyLabel: String { draft.provider == .elevenlabs ? "ElevenLabs API key" : "\(draft.provider.company) API key" }
    private var keyPrompt: String {
        if hasKey { return "Saved. Empty keeps it" }
        return draft.provider == .elevenlabs ? "Empty for a public agent" : "\(draft.provider.company) API key"
    }

    private func save() {
        do {
            try draft.check()
            if !key.isEmpty, let host = draft.provider.host { try KeyStore.save(key.trimmed, for: host); key = ""; checkKey() }
            if link.live { link.stop("Voice conversation ended: the setting changed.") }
            VoiceChoice.saved = draft; saved = draft
            message = draft.provider == .local ? "Sthyra's own speech is on." : "Saved. Press Start Talking or double-tap \(engine.talkKey.shortcut.short)."
        } catch { message = error.localizedDescription }
    }
}
