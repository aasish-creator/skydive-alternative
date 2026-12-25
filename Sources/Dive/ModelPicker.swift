import AppKit
import DiveCore
import Security
import SwiftUI

/// API keys live in the login keychain, one per server.
enum KeyStore {
    private static let service = "Sthyra AI key"
    /// The name keys were saved under before this app was called Sthyra. They are still read, so nobody pastes a key twice.
    private static let earlier = "OsmoDive AI key"

    private static func query(_ server: String, _ service: String = service) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: server]
    }
    static func read(_ server: String?) -> String? {
        guard let server else { return nil }
        return find(query(server)) ?? find(query(server, earlier))
    }
    private static func find(_ query: [String: Any]) -> String? {
        var q = query, out: CFTypeRef?
        q[kSecReturnData as String] = true
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func save(_ key: String, for server: String) throws {
        let data = [kSecValueData as String: Data(key.utf8)]
        var status = SecItemUpdate(query(server) as CFDictionary, data as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query(server).merging(data) { a, _ in a } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw DiveError("The key could not be saved in the keychain.") }
    }
}

extension ModelChoice {
    static var saved: ModelChoice {
        get { UserDefaults.standard.data(forKey: "ai").flatMap { try? JSONDecoder().decode(ModelChoice.self, from: $0) } ?? ModelChoice(.claude) }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "ai") }
    }
}

/// What the owner is filling in on the AI Model page, kept while other pages show.
@MainActor final class PickerForm: ObservableObject {
    @Published var draft: ModelChoice
    @Published var key = ""
    @Published var found = ModelList()
    @Published var message = ""
    @Published var conn: Connections?
    /// The last key test, and whether one is running.
    @Published var check: KeyCheck?
    @Published var checking = false
    /// "Copied" shows on the setup prompt button for a moment.
    @Published var copied = false
    let live: Bool
    init(draft: ModelChoice, connections: Connections? = nil) { self.draft = draft; conn = connections; live = connections == nil }
}

struct ModelPicker<M: DiveModel>: View {
    @ObservedObject var engine: M
    /// Owned by the window, so an unsaved address, model or key survives a switch to another page.
    @ObservedObject var form: PickerForm
    private var draft: ModelChoice { get { form.draft } nonmutating set { form.draft = newValue } }
    private var key: String { get { form.key } nonmutating set { form.key = newValue } }
    private var found: ModelList { get { form.found } nonmutating set { form.found = newValue } }
    private var message: String { get { form.message } nonmutating set { form.message = newValue } }
    private var conn: Connections? { get { form.conn } nonmutating set { form.conn = newValue } }
    /// False in --render-ui pictures: show the given connections and check nothing.
    private var live: Bool { form.live }

    private var serves: Bool { (draft.kind == .local || draft.kind == .api) && !draft.isClaudeKey }

    /// What the owner picks. A Claude API key is an API server underneath, in Anthropic's own format.
    private enum Lane: Hashable { case claude, claudeKey, chatgpt, local, api }
    private var lane: Binding<Lane> {
        Binding(get: {
            if draft.isClaudeKey { return .claudeKey }
            switch draft.kind { case .claude: return .claude; case .chatgpt: return .chatgpt; case .local: return .local; case .api: return .api }
        }, set: pick)
    }

    /// A new choice starts from what is in use, when it is the same kind, else from the first preset.
    private func pick(_ lane: Lane) {
        message = ""; found = ModelList(); key = ""; form.check = nil
        let now = engine.ai
        switch lane {
        case .claudeKey: draft = now.isClaudeKey ? now : .claudeKey()
        case .api: draft = now.kind == .api && !now.isClaudeKey ? now : ModelChoice(.api, address: ModelChoice.presets.first { $0.kind == .api }?.address ?? "")
        case .claude, .chatgpt, .local:
            let kind: ModelChoice.Kind = lane == .claude ? .claude : lane == .chatgpt ? .chatgpt : .local
            draft = now.kind == kind ? now : ModelChoice(kind, address: ModelChoice.presets.first { $0.kind == kind }?.address ?? "")
        }
    }

    private var presets: [(name: String, kind: ModelChoice.Kind, address: String)] { ModelChoice.presets.filter { $0.kind == draft.kind } }

    /// `kind` is the connection whose state shows on the tile; the Claude API key tile shows none.
    private struct Provider { let lane: Lane, kind: ModelChoice.Kind?, title: String, detail: String, symbol: String, beta: Bool }
    private let providers = [
        Provider(lane: .claude, kind: .claude, title: "Claude plan", detail: "Your Claude Code login", symbol: "sparkle", beta: false),
        Provider(lane: .claudeKey, kind: nil, title: "Claude API key", detail: "Fast, billed per token", symbol: "bolt.fill", beta: false),
        Provider(lane: .chatgpt, kind: .chatgpt, title: "ChatGPT plan", detail: "Your Codex login", symbol: "bubble.left.fill", beta: true),
        Provider(lane: .local, kind: .local, title: "Local model", detail: "Ollama or LM Studio", symbol: "desktopcomputer", beta: true),
        Provider(lane: .api, kind: .api, title: "Other API key", detail: "OpenAI, Gemini and more", symbol: "key.fill", beta: true),
    ]

    /// Picks a Claude model for one lane. Empty stands for Sthyra's own choice, so a plan follows it in later versions.
    private func claude(_ lane: WritableKeyPath<ModelChoice, String>, _ standard: ClaudeModel) -> Binding<String> {
        Binding(get: { let id = draft[keyPath: lane].trimmed; return id.isEmpty ? standard.id : id }, set: { id in
            let before = draft
            draft[keyPath: lane] = draft.kind == .claude && id == standard.id ? "" : id
            // Claude already answers, so another Claude model needs no second click.
            if live, draft != before, key.isEmpty, before == engine.ai { use() }
        })
    }

    @ViewBuilder private var claudeLanes: some View {
        ModelCards(title: "Everyday requests", note: "Answers almost everything you say.", choice: claude(\.model, .quick), standard: .quick)
        ModelCards(title: "Hard requests", note: "Takes over long or unclear jobs. It thinks first, so it is slower.", choice: claude(\.strong, .hard), standard: .hard)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s + 2) {
                SectionTitle("Provider")
                HStack(alignment: .top, spacing: Space.s + 2) { ForEach(providers, id: \.lane, content: tile) }
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let problem = engine.aiProblem, draft == engine.ai {
                Notice(text: problem)
            }
            if let note = setupNote {
                Notice(text: note, button: Connections.setupScript(draft.kind) == nil ? nil : "Set Up") {
                    if let script = Connections.setupScript(draft.kind) { setUp(script) }
                }
            }
            if draft.kind == .chatgpt {
                SettingsSection("Model") {
                    field("Model") { Field("Model", text: $form.draft.model, hint: "Codex default"); models }
                    if !found.main.isEmpty {
                        RowDivider(icon: false)
                        field("Recommended") { chips(found.main) }
                    }
                    if !found.other.isEmpty {
                        RowDivider(icon: false)
                        field("Other models") {
                            VStack(alignment: .leading, spacing: 6) {
                                chips(found.other)
                                Text("They work, but may be slower.").font(.rowDetail).foregroundStyle(Color.quiet)
                            }
                        }
                    }
                    RowDivider(icon: false)
                    field("Hard requests") { Field("Stronger model", text: $form.draft.strong, hint: "Optional stronger model") }
                }
                if let slow = found.note(for: draft.model) ?? found.note(for: draft.strong) {
                    Label(slow, systemImage: "tortoise.fill").font(.rowDetail).foregroundStyle(Color.warn).padding(.leading, Space.l)
                }
            }
            if draft.kind == .claude { claudeLanes }
            if draft.isClaudeKey {
                claudeLanes
                SettingsSection("Key", footer: "Talks to Anthropic directly and is billed per token to your Anthropic account, not your Claude plan. Keeps a cache warm: one small cache write when Sthyra starts or you switch to it. After that only your requests cost. The key is kept in your login keychain.") {
                    field("API key") {
                        Field("Anthropic API key", secret: $form.key, hint: "Empty keeps the saved key")
                        Button("Paste") { paste() }.fixedSize().accessibilityHint("Fills the key from the clipboard")
                        Button("Test") { test() }.fixedSize().disabled(form.checking).accessibilityHint("Checks the key with a free call")
                    }
                    keyStatus
                }
            }
            if serves {
                SettingsSection("Server", footer: draft.kind == .api ? "The key is kept in your login keychain, saved for this server only." : nil) {
                    field("Address") {
                        Field("Server address", text: $form.draft.address, hint: "https://…")
                        SoftMenu("Presets") { ForEach(presets, id: \.name) { p in Button(p.name) { draft.address = p.address } } }
                            .accessibilityLabel("Server presets")
                    }
                    RowDivider(icon: false)
                    field("Model") { Field("Model", text: $form.draft.model, hint: "Model name"); models }
                    RowDivider(icon: false)
                    field("Hard requests") { Field("Stronger model", text: $form.draft.strong, hint: "Optional stronger model") }
                    if draft.kind == .api {
                        RowDivider(icon: false)
                        field("API key") {
                            Field("API key", secret: $form.key, hint: "Empty keeps the saved key")
                            Button("Paste") { paste() }.fixedSize().accessibilityHint("Fills the key from the clipboard")
                            Button("Test") { test() }.fixedSize().disabled(form.checking).accessibilityHint("Checks the key with a free call")
                        }
                        keyStatus
                    }
                }
            }
            HStack(spacing: Space.m) {
                if !message.isEmpty {
                    Text(message).font(.rowDetail).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if draft != engine.ai || !key.isEmpty {
                    Button("Use This AI") { use() }.buttonStyle(MainButton()).controlSize(.large)
                } else {
                    Label("In use", systemImage: "checkmark.circle.fill").font(.rowTitle).foregroundStyle(Color.good)
                }
            }
            .padding(.horizontal, Space.l)
            SettingsSection {
                SettingRow("Set up another AI", symbol: "doc.on.clipboard", detail: "Copy a prompt for Claude Code, Codex or any AI. It walks you through.") {
                    Button(form.copied ? "Copied" : "Copy Setup Prompt") { copyPrompt() }
                        .accessibilityHint("Copies a setup prompt to paste into your own AI")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A key typed for one server must not go to another.
        .onChange(of: draft.address) { _ in key = ""; found = ModelList(); form.check = nil }
        .onChange(of: form.key) { _ in form.check = nil }
        // A new provider is chosen through pick(). HomeWindow copies engine.ai into the form when it changes.
        // Checks what is set up on this Mac. While the chosen AI is not ready, it checks again every 3 seconds for up to 10 minutes.
        .task(id: draft.kind) {
            guard live else { return }
            var before = conn?.state(draft.kind)
            for _ in 0..<200 {
                let c = await Connections.detect()
                if Task.isCancelled { return }
                conn = c
                let now = c.state(draft.kind)
                if now == nil || now == .ready { return arrive(c, setUpNow: before != nil && before != .ready) }
                before = now
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    private func tile(_ p: Provider) -> some View {
        let chosen = lane.wrappedValue == p.lane
        return Button { if !chosen { pick(p.lane) } } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    IconTile(symbol: p.symbol, size: 30)
                    Spacer(minLength: 0)
                    if p.beta { Badge("Beta") }
                }
                .padding(.bottom, 5)
                Text(p.title).font(.rowTitle).lineLimit(1).minimumScaleFactor(0.85)
                Text(p.detail).font(.system(size: 11.5)).foregroundStyle(Color.quiet).lineLimit(2, reservesSpace: true)
                if let k = p.kind, let s = conn?.state(k) { StateLabel(state: s, local: k == .local) } else { Text(" ").font(.system(size: 11)) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(Space.m)
            .panel(Space.tile, chosen: chosen)
            .contentShape(RoundedRectangle(cornerRadius: Space.tile, style: .continuous))
        }
        .buttonStyle(CardButton())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }

    private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View { FieldRow(label, content: content) }

    /// Ready, not signed in, or not set up, as a small coloured line.
    private struct StateLabel: View {
        let state: Connections.State, local: Bool
        var body: some View {
            let (text, color): (String, Color) = switch state {
            case .ready: ("Ready", .good)
            case .signedOut: ("Not signed in", .warn)
            case .missing: (local ? "None running" : "Not set up", .quiet)
            }
            HStack(spacing: 4) {
                Lamp(color: color)
                Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.quiet)
            }
        }
    }

    private var setupNote: String? {
        switch (draft.kind, conn?.state(draft.kind)) {
        case (.claude, .missing?): "Claude Code is not on this Mac. Set up installs it and signs you in."
        case (.claude, .signedOut?): "Claude Code is not signed in. Set up signs you in."
        case (.chatgpt, .missing?): "Codex is not on this Mac. Set up installs it and signs you in with ChatGPT."
        case (.chatgpt, .signedOut?): "Codex is not signed in with ChatGPT. Set up signs you in."
        case (.local, .missing?): "No Ollama or LM Studio is running on this Mac. Start one and Sthyra finds it."
        default: nil
        }
    }

    /// Opens the setup in Terminal, so the owner sees every command and signs in there.
    private func setUp(_ script: String) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Sthyra setup \(draft.kind.rawValue).command")
        do {
            try script.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            NSWorkspace.shared.open(file)
            message = "Finish the steps in Terminal. Sthyra switches over when you are signed in."
        } catch { message = "Setup could not start: \(error.localizedDescription)" }
    }

    /// The chosen AI is ready. Fill in what is known, and switch to it when the owner just set it up.
    private func arrive(_ c: Connections, setUpNow: Bool) {
        if draft.kind == .local, let found = c.local, draft.model.isEmpty { draft.address = found.address; draft.model = found.model }
        if draft.kind == .chatgpt, found.isEmpty { load() }
        if setUpNow, draft != engine.ai { use(); if message.isEmpty { message = "Connected. Sthyra now uses this AI." } }
    }

    /// The models the chosen plan or server offers. Pick one for normal requests, or set it as the stronger one.
    private var models: some View {
        SoftMenu("Models") {
            if found.isEmpty { Button("Load list") { load() } }
            if found.other.isEmpty {
                ForEach(found.main, id: \.self) { item($0) }
            } else {
                Section("Recommended") { ForEach(found.main, id: \.self) { item($0) } }
                Section("Other models, may be slower") { ForEach(found.other, id: \.self) { item($0) } }
            }
        }.accessibilityLabel("Load or pick a model")
    }

    private func item(_ m: String) -> some View {
        Menu(m) {
            Button("Use for requests") { draft.model = m }
            Button("Use for hard requests") { draft.strong = m }
        }
    }

    /// Each model as a button. A click picks it for requests; the right-click menu sets it for hard requests.
    private func chips(_ names: [String]) -> some View {
        Flow(spacing: 8) {
            ForEach(names, id: \.self) { m in
                let chosen = draft.model == m
                Button { draft.model = m } label: {
                    Text(m).font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10).padding(.vertical, 4.5)
                        .foregroundStyle(chosen ? Color.onDive : Color.ink)
                        .background { if chosen { Color.clear.carved(Capsule(), .small, fill: .dive) } else { Color.clear.raised(Capsule(), .small) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .contextMenu { Button("Use for hard requests") { draft.strong = m } }
                .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Under the key: the test result on the left, and the provider's key page on the right.
    private var keyStatus: some View {
        HStack(spacing: Space.s) {
            if form.checking {
                ProgressView().controlSize(.small)
                Text("Testing the key").font(.rowDetail).foregroundStyle(Color.quiet)
            } else if let c = form.check {
                Image(systemName: c.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(c.ok ? Color.good : Color.warn)
                Text(c.line).font(.rowDetail).foregroundStyle(c.ok ? Color.ink : Color.quiet).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Copy your key, then press Paste and Test.").font(.rowDetail).foregroundStyle(Color.quiet)
            }
            Spacer(minLength: 0)
            if let p = KeyHelp.provider(for: try? draft.server()) {
                Button("Get a Key") { NSWorkspace.shared.open(p.page) }.controlSize(.small)
                    .help("Opens the \(p.name) page where you make a key")
            }
        }
        .padding(.leading, FieldRow<EmptyView>.inset).padding(.trailing, Space.l).padding(.bottom, Space.m)
        .accessibilityElement(children: .contain)
    }

    /// Fills the key from the clipboard when it looks like a key for this server. The clipboard text is never shown.
    private func paste() {
        let server = try? draft.server()
        if let k = KeyHelp.key(in: NSPasteboard.general.string(forType: .string) ?? "", for: server) {
            key = k
            form.check = KeyCheck(ok: true, line: "Key pasted. Press Test to check it.")
        } else {
            let name = KeyHelp.provider(for: server)?.name ?? "API"
            let article = "AEIOU".contains(name.prefix(1)) ? "an" : "a"
            form.check = KeyCheck(ok: false, line: "The clipboard has no \(article) \(name) key. Copy it, then press Paste.")
        }
    }

    /// Checks the typed key, or the saved one, without spending anything.
    private func test() {
        guard let server = try? draft.server() else { form.check = KeyCheck(ok: false, line: "Fix the address first."); return }
        let k = key.trimmed.isEmpty ? (live ? KeyStore.read(draft.keyName) : nil) : key.trimmed
        form.checking = true; form.check = nil
        Task {
            let result = await ServerSession.check(server, key: k, model: draft.model)
            form.check = result; form.checking = false
        }
    }

    private func copyPrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(SetupPrompt.text, forType: .string)
        form.copied = true
        Task { try? await Task.sleep(nanoseconds: 2_000_000_000); form.copied = false }
    }

    /// A typed key is saved for the typed server only.
    private func keep() throws {
        guard draft.kind == .api, !key.isEmpty else { return }
        _ = try draft.server()
        guard let name = draft.keyName else { return }
        try KeyStore.save(key.trimmed, for: name); key = ""
    }

    private func load() {
        if draft.kind == .chatgpt {
            message = "Loading models"
            Task {
                do { found = try await CodexSession.allModels(); message = found.isEmpty ? "No models found." : "\(found.count) models on your ChatGPT plan." }
                catch { message = error.localizedDescription }
            }
            return
        }
        do {
            try keep()
            let server = try draft.server(), key = draft.kind == .api ? KeyStore.read(draft.keyName) : nil
            message = "Loading models"
            Task {
                do { found = ModelList(main: try await ServerSession.models(server, key: key)); message = found.isEmpty ? "No models found." : "\(found.count) models. Open the menu again." }
                catch { message = error.localizedDescription }
            }
        } catch { message = error.localizedDescription }
    }

    private func use() {
        do { try keep(); try engine.use(draft); message = "" } catch { message = error.localizedDescription }
    }
}

/// One lane of Claude models: a card for each, and a menu with the earlier ones.
private struct ModelCards: View {
    let title: String, note: String
    @Binding var choice: String
    let standard: ClaudeModel

    /// The four current models, and the chosen one when it is an earlier or unknown one.
    private var shown: [ClaudeModel] {
        ClaudeModel.current.contains { $0.id == choice } ? ClaudeModel.current
            : ClaudeModel.current + [ClaudeModel.named(choice) ?? ClaudeModel(id: choice, name: choice, note: "Your own choice")]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s + 2) {
            HStack(alignment: .lastTextBaseline, spacing: Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    SectionTitle(title)
                    Text(note).font(.rowDetail).foregroundStyle(Color.quiet).padding(.leading, Space.l)
                }
                Spacer(minLength: 0)
                SoftMenu("Earlier models") {
                    ForEach(ClaudeModel.earlier) { m in
                        Button { choice = m.id } label: { if m.id == choice { Label(m.name, systemImage: "checkmark") } else { Text(m.name) } }
                    }
                }
                .accessibilityLabel("Earlier models for \(title.lowercased())")
            }
            HStack(alignment: .top, spacing: Space.s + 2) { ForEach(shown, content: card) }
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func card(_ m: ClaudeModel) -> some View {
        let chosen = m.id == choice
        return Button { choice = m.id } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(m.name).font(.system(size: 17, weight: .semibold)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(Color.dive).opacity(chosen ? 1 : 0)
                }
                Text(m.note).font(.system(size: 11.5)).foregroundStyle(Color.quiet).lineLimit(2, reservesSpace: true)
                Text(m.id == standard.id ? "Recommended" : " ").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.dive)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, Space.m + 2).padding(.vertical, Space.m)
            .panel(Space.tile, chosen: chosen)
            .contentShape(RoundedRectangle(cornerRadius: Space.tile, style: .continuous))
        }
        .buttonStyle(CardButton())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}
