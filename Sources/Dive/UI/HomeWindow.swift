import AppKit
import DiveCore
import SwiftUI

/// The pages of the Sthyra window, in sidebar order.
enum Page: String, CaseIterable, Identifiable {
    case home, listening, ai, actions, general
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: "Home"
        case .listening: "Listening"
        case .ai: "AI Model"
        case .actions: "Actions & Safety"
        case .general: "General"
        }
    }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .listening: "waveform"
        case .ai: "sparkles"
        case .actions: "hand.raised.fill"
        case .general: "gearshape.fill"
        }
    }
    /// The short name in the bar at the top.
    var tab: String { self == .actions ? "Safety" : title }
}

/// The Sthyra window: pages raised out of one sheet, a bar of pages at the top, and setup on Home until everything is ready.
struct HomeWindow<M: DiveModel>: View {
    @ObservedObject var engine: M
    @State private var page: Page
    @State private var permissions: Permissions
    /// Pictures made by --render-ui keep the given permissions and connections.
    private let frozen: Bool
    @StateObject private var form: PickerForm

    /// `form` is only given by --render-ui pictures, to show a filled-in AI Model page.
    init(engine: M, page: Page = .home, permissions: Permissions? = nil, connections: Connections? = nil, form: PickerForm? = nil) {
        self.engine = engine
        _page = State(initialValue: page)
        _permissions = State(initialValue: permissions ?? .now())
        frozen = permissions != nil
        _form = StateObject(wrappedValue: form ?? PickerForm(draft: connections == nil ? .saved : engine.ai, connections: connections))
    }

    /// Steps left before Sthyra can work.
    private var missing: Int {
        (permissions.trusted ? 0 : 1) + (permissions.hears == nil ? 0 : 1) + (engine.needsSpeech ? 1 : 0) + (engine.hearingKeyMissing == nil ? 0 : 1)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.surface.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    content
                }
                .padding(.horizontal, Space.xxl).padding(.top, page == .home ? 74 : 96).padding(.bottom, Space.xxl)
                .frame(maxWidth: page == .home ? 860 : 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .id(page)
            // Rows fade out before they reach the bar.
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.35), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: 78).frame(maxHeight: .infinity, alignment: .top)
                .overlay(Rectangle().padding(.top, 78)))
            TopBar(page: $page, missing: missing)
        }
        .foregroundStyle(Color.ink)
        .buttonStyle(SoftButton())
        .toggleStyle(SlideSwitch())
        // The title bar is see-through: the bar of pages sits beside the window buttons.
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 780, idealWidth: 900, minHeight: 560, idealHeight: 700)
        // First run can switch the AI by itself. Show what is in use.
        .onChange(of: engine.ai) { now in form.draft = now }
        // Reads the macOS switches once a second while the window shows, and stops when it closes.
        .task {
            guard !frozen else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                permissions = .now(lookingAtPictures: engine.pictures, before: permissions)
                engine.noticeSpeech()
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .home: HomePage(engine: engine, permissions: permissions, open: { page = $0 })
        case .listening: ListeningPage(engine: engine)
        case .ai: AIPage(engine: engine, form: form)
        case .actions: ActionsPage(engine: engine, permissions: permissions)
        case .general: GeneralPage(trusted: permissions.trusted)
        }
    }
}

/// The pages in a groove at the top, with the name beside the window buttons and the app's state on the right.
private struct TopBar: View {
    @Binding var page: Page
    let missing: Int
    /// The room macOS takes for its three buttons.
    private let windowButtons: CGFloat = 62
    var body: some View {
        ZStack {
            Segments("Pages", Page.allCases, selection: $page, large: true, label: \.tab, spoken: \.title)
            HStack {
                Name().padding(.leading, windowButtons)
                Spacer()
                HStack(spacing: 7) {
                    Lamp(color: missing == 0 ? .good : .warn)
                    Text(missing == 0 ? "Ready" : "\(missing) to set up").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.quiet)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(missing == 0 ? "Ready" : "\(missing) setup \(missing == 1 ? "step" : "steps") left")
            }
        }
        .padding(.horizontal, Space.xl).padding(.top, 7)
    }
}

/// A page title with one short line under it.
private struct PageHeader: View {
    let title: String, line: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.pageTitle).tracking(-0.7).accessibilityAddTraits(.isHeader)
            Text(line).font(.system(size: 14)).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, Space.l)
    }
}

// MARK: - Home

private struct HomePage<M: DiveModel>: View {
    @ObservedObject var engine: M
    let permissions: Permissions
    let open: (Page) -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.controlActiveState) private var active
    private let tips: [(symbol: String, label: String, say: String)] = [
        ("app.badge", "Open", "“open Notes”"), ("magnifyingglass", "Search", "“search Wikipedia for Saturn”"),
        ("cursorarrow.click.2", "Click", "“click Save”"), ("arrow.up.and.down", "Move", "“scroll down”, “next tab”"),
    ]

    /// The model that answers, and where it comes from.
    private var brain: (model: String, from: String) {
        let ai = engine.ai, own = ai.model.trimmingCharacters(in: .whitespaces)
        if ai.isClaudeKey { return (ClaudeModel.title(own.isEmpty ? ClaudeModel.quick.id : own), "Your Claude API key") }
        switch ai.kind {
        case .claude: return (ClaudeModel.title(own.isEmpty ? ClaudeModel.quick.id : own), "Your Claude plan")
        case .chatgpt: return (own.isEmpty ? "Codex default" : own, "Your ChatGPT plan")
        case .local: return (own.isEmpty ? "No model yet" : own, "On this Mac")
        case .api: return (own.isEmpty ? "No model yet" : own, "Your API key")
        }
    }
    private var shortcut: TalkShortcut { engine.talkKey.shortcut }
    private var ready: Bool { permissions.trusted && permissions.hears == nil && !engine.needsSpeech && engine.hearingKeyMissing == nil }

    var body: some View {
        UpdateBanner()
        VStack(spacing: Space.l + 2) {
            // It rests while another app is in front.
            Orb(mood: engine.handsFree ? .openMic : .calm, size: 156, moving: !still && active != .inactive)
            VStack(spacing: Space.m) {
                HStack(spacing: Space.s + 2) {
                    Text("Hold")
                    Keycap(shortcut.short, wide: true, size: 17)
                    Text("and speak")
                }
                .font(.system(size: 21, weight: .semibold)).tracking(-0.3)
                .padding(.horizontal, 26).frame(height: 60)
                .raised(Capsule(), .panel)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Hold \(shortcut.name) and speak")
                Text("Let go to send. Click anything or press a key to stop.").font(.system(size: 13)).foregroundStyle(Color.quiet)
            }
        }
        .frame(maxWidth: .infinity)
        UsageNotice()
        if !ready {
            SettingsSection("Finish setup") {
                SettingRow("Accessibility", symbol: "accessibility",
                           detail: permissions.trusted ? "On" : "Lets Sthyra click, type and scroll for you.") {
                    if permissions.trusted { Done() } else {
                        Button("Turn On") { openAccessibilitySettings() }.buttonStyle(MainButton())
                    }
                }
                if let hears = permissions.hears {
                    RowDivider()
                    SettingRow("Microphone", symbol: "mic.fill", detail: hears.note) {
                        if let pane = hears.pane { Button("Open Settings") { openPrivacy(pane) } }
                        else { Button("Allow") { Task { _ = await Voice.access() } }.buttonStyle(MainButton()) }
                    }
                }
                if let company = engine.hearingKeyMissing {
                    RowDivider()
                    SettingRow("\(company) key", symbol: "key.fill", detail: "\(company) hears your \(engine.language.english). It needs your own API key.") {
                        Button("Add Key") { open(.listening) }.buttonStyle(MainButton())
                    }
                }
                if engine.needsSpeech || (SpeechSetup.supported && !engine.language.online && engine.speechSetup.state == .done) {
                    RowDivider()
                    SpeechRow(engine: engine, setup: engine.speechSetup)
                }
            }
        }
        HStack(alignment: .top, spacing: Space.m) {
            Card(label: "AI model", value: brain.model, note: brain.from, open: { open(.ai) })
            Card(label: "Hands-free", value: engine.handsFree ? "On" : "Off", note: engine.handsFreeLine(engine.doubleTapHint)) {
                Toggle("Hands-free", isOn: Binding(get: { engine.handsFree }, set: { engine.switchHandsFree($0) }))
                    .disabled(!engine.canHandsFree && !engine.handsFree)
            }
            Card(label: "Risky steps", value: engine.asks ? "Asks first" : "Never asks", note: engine.asks ? "Before sending, deleting or paying." : "Sends, deletes and pays without asking.", open: { open(.actions) })
        }
        .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: Space.s + 2) {
            SectionTitle("Try saying")
            HStack(spacing: 0) {
                ForEach(Array(tips.enumerated()), id: \.element.label) { n, tip in
                    if n > 0 { Groove(vertical: true).padding(.vertical, Space.l) }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: tip.symbol).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color.dive).accessibilityHidden(true)
                            Text(tip.label).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.quiet)
                        }
                        Text(tip.say).font(.system(size: 13.5, weight: .medium)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, Space.l).padding(.vertical, Space.l)
                    .accessibilityElement(children: .combine)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .panel()
            Text("Keep talking: up to three requests run at once.").font(.rowDetail).foregroundStyle(Color.quiet).padding(.leading, Space.l)
        }
    }
}

/// One fact about Sthyra on Home, large enough to read at a glance. With `open`, the whole card is a button.
private struct Card<Control: View>: View {
    let label: String, value: String, note: String
    var open: (() -> Void)?
    let control: Control

    init(label: String, value: String, note: String, @ViewBuilder control: () -> Control) {
        self.label = label; self.value = value; self.note = note; self.control = control()
    }

    var body: some View {
        if let open { Button(action: open) { face }.buttonStyle(CardButton()).accessibilityHint("Opens its settings") } else { face }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.quiet)
                Spacer(minLength: Space.s)
                if open != nil { Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.quiet).accessibilityHidden(true) }
                control
            }
            .frame(height: 22)
            Text(value).font(.system(size: 21, weight: .semibold)).tracking(-0.4).lineLimit(1).truncationMode(.middle)
            Text(note).font(.rowDetail).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, Space.l + 2).padding(.vertical, Space.l)
        .panel()
        .contentShape(RoundedRectangle(cornerRadius: Space.card, style: .continuous))
    }
}

extension Card where Control == EmptyView {
    init(label: String, value: String, note: String, open: @escaping () -> Void) {
        self.init(label: label, value: value, note: note) { EmptyView() }
        self.open = open
    }
}

/// A green tick for a finished step.
private struct Done: View {
    var body: some View {
        Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color.good).accessibilityLabel("Done")
    }
}

/// Parakeet speech: offer, progress, failure and done. Apple's speech recognition keeps working meanwhile.
struct SpeechRow<M: DiveModel>: View {
    @ObservedObject var engine: M
    @ObservedObject var setup: SpeechSetup
    var body: some View {
        if !SpeechSetup.supported {
            SettingRow("Apple speech", symbol: "waveform", detail: SpeechSetup.intel)
        } else {
            switch setup.state {
            case .running(let step):
                SettingRow("Installing Parakeet speech", symbol: "arrow.down", detail: "\(step). Keep Sthyra open; holding \(engine.talkKey.shortcut.short) still works meanwhile.") {
                    ProgressView().controlSize(.small)
                }
            case .failed(let why):
                SettingRow("Speech setup failed", symbol: "exclamationmark.triangle.fill", detail: why) {
                    Button("Try Again") { engine.setUpSpeech() }
                }
            case .idle where !engine.speechInstalled, .done where !engine.speechInstalled:
                SettingRow("Parakeet speech", symbol: "waveform", detail: "Understands you far better than Apple speech. Runs on this Mac. About 2.5 GB.", badge: "Recommended") {
                    Button("Set Up") { engine.setUpSpeech() }.buttonStyle(MainButton())
                }
            case .idle, .done:
                SettingRow("Parakeet speech", symbol: "waveform",
                           detail: engine.speechReady || setup.state != .done ? "Runs on this Mac and understands you far better than Apple speech." : "Installed. If it does not start, reopen Sthyra.") {
                    Done()
                }
            }
        }
    }
}

// MARK: - Listening

/// Speech, hands-free, Instant mode, the Voice connector (Gemini Live, ElevenLabs, OpenAI Realtime), spoken replies and eye tracking.
private struct ListeningPage<M: DiveModel>: View {
    @ObservedObject var engine: M
    var body: some View {
        PageHeader(title: "Listening", line: "How Sthyra hears you.")
        SettingsSection("Language") { LanguageRow(engine: engine) }
        TalkShortcutSection(talk: engine.talkKey)
        if !engine.language.online { SettingsSection("Speech") { SpeechRow(engine: engine, setup: engine.speechSetup) } }
        SettingsSection("Hands-free", footer: engine.language.online ? nil : engine.doubleTapHint) {
            ToggleRow(title: "Hands-free", symbol: "mic.fill",
                      detail: engine.handsFreeLine("Just talk. Say “stop listening” to end."),
                      isOn: Binding(get: { engine.handsFree }, set: { engine.switchHandsFree($0) }))
                .disabled(!engine.canHandsFree && !engine.handsFree)
            RowDivider()
            ToggleRow(title: "Only listen after “Sthyra”", symbol: "text.bubble.fill",
                      detail: "Ignores talk that does not start with its name. “Stop” always works.", isOn: $engine.nameOnly)
        }
        SettingsSection("While you talk", footer: engine.language.online ? "\(engine.language.english) is heard when you let go of \(engine.talkKey.shortcut.short), so Instant mode has to wait until then."
                        : "Works when you hold \(engine.talkKey.shortcut.short) and in hands-free.") {
            ToggleRow(title: "Instant mode", symbol: "bolt.fill",
                      detail: "It acts while you still talk. Sending, deleting and paying wait until you finish.",
                      badge: "Beta", isOn: $engine.instant)
        }
        VoiceSettings(engine: engine)
        SpokenRepliesSettings(engine: engine)
        SettingsSection("Eye tracking") {
            SettingRow("Eye tracking", symbol: "eye.fill", detail: "Say “open this” and look at it. Uses the camera while Sthyra listens. Camera pictures stay on this Mac.", badge: "Experimental") {
                Toggle("Eye tracking", isOn: Binding(get: { engine.eyes }, set: { engine.setEyes($0) }))
            }
            if engine.eyes {
                RowDivider()
                ToggleRow(title: "Show where I look", symbol: "scope", detail: "A soft ring follows your eyes.", isOn: $engine.showEyes)
                RowDivider()
                SettingRow("Calibration", symbol: "target", detail: "About 40 seconds of dots. Escape ends it.") {
                    Button("Set Up Again") { engine.calibrate() }
                }
            }
        }
    }
}

// MARK: - AI

/// Open slot: the fast API model choice goes in a `SettingsSection` under the picker.
private struct AIPage<M: DiveModel>: View {
    @ObservedObject var engine: M
    let form: PickerForm
    var body: some View {
        PageHeader(title: "AI Model", line: "The AI that plans what to click and type. Names and text on screen go to it.")
        ModelPicker(engine: engine, form: form)
    }
}

// MARK: - Actions

private struct ActionsPage<M: DiveModel>: View {
    @ObservedObject var engine: M
    let permissions: Permissions
    private let newEnough: Bool = { if #available(macOS 14, *) { true } else { false } }()
    var body: some View {
        PageHeader(title: "Actions & Safety", line: "What Sthyra may do on its own.")
        SettingsSection("Risky steps", footer: "Password fields and dangerous commands are refused either way.") {
            SettingRow("Before risky steps", symbol: "hand.raised.fill",
                       detail: engine.asks ? "Asks before sending, deleting, paying and similar steps." : "Runs them without asking.") {
                Segments("Before risky steps", [true, false], selection: $engine.asks) { $0 ? "Ask first" : "Never ask" }
            }
        }
        SettingsSection("Screen") {
            ToggleRow(title: "Look at pictures", symbol: "photo.fill",
                      detail: newEnough ? "When a request needs it, your AI gets one picture of the window or screen." : "Needs macOS 14 or later.",
                      isOn: Binding(get: { engine.pictures }, set: { engine.setPictures($0) }))
                .disabled(!newEnough && !engine.pictures)
        }
        if engine.pictures, !permissions.sees {
            Notice(text: "Allow Sthyra under Screen & System Audio Recording, then reopen it.", button: "Open Settings") { openPrivacy("Privacy_ScreenCapture") }
        }
        SettingsSection("Requests") {
            SettingRow("Stop any time", symbol: "stop.fill", detail: "Click anything or press any key. While Sthyra asks something, press Escape or say “stop”.") {
                Keycap("esc")
            }
            RowDivider()
            ToggleRow(title: "Simultaneous tasks", symbol: "square.stack.3d.up.fill",
                      detail: "Tasks joined by “also”, “at the same time” or “meanwhile” run at once, up to three.",
                      isOn: $engine.simultaneous)
        }
    }
}

// MARK: - General

private struct GeneralPage: View {
    let trusted: Bool
    @AppStorage(MenuBarOnly.key) private var menuBarOnly = false
    var body: some View {
        PageHeader(title: "General", line: Updates.checks ? "Menu bar, updates, privacy and permissions." : "Menu bar, privacy and permissions.")
        SettingsSection("Menu bar") {
            ToggleRow(title: MenuBarOnly.title, symbol: "menubar.rectangle", detail: MenuBarOnly.note, isOn: $menuBarOnly)
        }
        if Updates.checks { SettingsSection("Updates") { UpdateToggle() } }
        SettingsSection("Privacy") {
            PrivacyToggle()
            if Usage.canSend { RowDivider(); UsageToggle() }
        }
        SettingsSection("Permissions") {
            SettingRow("Accessibility", symbol: "accessibility", detail: trusted ? "On. Sthyra can click and type." : "Off. Sthyra cannot click or type yet.") {
                Button("Open Settings") { openAccessibilitySettings() }
            }
        }
        HStack {
            Text("Sthyra \(Updater.current.map { "version \($0)" } ?? "development build")").font(.rowDetail).foregroundStyle(Color.quiet)
            Spacer()
            Button("Quit Sthyra") { NSApp.terminate(nil) }
        }
    }
}

/// The Sthyra window: content under a see-through title bar, free to resize.
@MainActor func makeHomeWindow<V: View>(_ root: V) -> NSWindow {
    let controller = NSHostingController(rootView: root)
    // SwiftUI sets the smallest size only.
    controller.sizingOptions = [.minSize]
    let window = NSWindow(contentViewController: controller)
    window.title = "Sthyra"
    window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    // An empty toolbar only makes the title bar taller, so the window buttons sit level with the bar of pages.
    window.toolbar = NSToolbar()
    window.toolbarStyle = .unified
    window.isReleasedWhenClosed = false
    window.isMovableByWindowBackground = true
    window.setContentSize(NSSize(width: 900, height: 700))
    return window
}

@MainActor func openPrivacy(_ pane: String) {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
}
