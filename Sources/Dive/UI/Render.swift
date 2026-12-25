import AppKit
import DiveCore
import SwiftUI

/// `--only=overlay,window-ai` draws just the pictures whose names start with one of these.
/// `Sthyra --render-ui[=name]` draws every screen and state, light and dark, to <per-user temp>/sthyra-ui/<name>/ and quits.
/// It starts no AI session, microphone or speech helper, shows nothing on screen and never touches the mouse.
@MainActor enum UIRender {
    /// The per-user temporary folder ($TMPDIR), never shared /tmp, so another user cannot plant the base.
    static let base = FileManager.default.temporaryDirectory.appendingPathComponent("sthyra-ui", isDirectory: true).standardizedFileURL

    /// The folder name after `=`. Letters, digits, dot, dash and underscore only, and never "." or "..".
    static func name(_ arguments: [String] = CommandLine.arguments) -> String? {
        let given = arguments.first { $0.hasPrefix("--render-ui") }?.split(separator: "=", maxSplits: 1).dropFirst().first.map(String.init) ?? "after"
        return RenderName.valid(given) ? given : nil
    }

    static func refuse(_ why: String) -> Never { print(why); exit(2) }

    static func run() {
        guard let name = name() else { refuse("Use --render-ui=<name> with letters, digits, dot, dash or underscore.") }
        let folder: URL
        do { folder = try RenderName.prepare(base: base, name: name) } catch { refuse("\(error)") }
        let only = CommandLine.arguments.first { $0.hasPrefix("--only=") }.map { $0.dropFirst(7).split(separator: ",").map(String.init) }
        func wanted(_ title: String) -> Bool { only.map { $0.contains(where: title.hasPrefix) } ?? true }
        for dark in [false, true] {
            for (title, view) in Gallery.screens() where wanted(title) {
                shot(view, to: folder.appendingPathComponent("\(title)-\(dark ? "dark" : "light").png"), dark: dark)
            }
        }
        for dark in [false, true] where wanted("window-real-chrome") {
            let window = makeHomeWindow(HomeWindow(engine: PreviewModel(), permissions: Permissions(trusted: true, sees: true, hears: nil), connections: Connections(claude: .ready, chatgpt: .signedOut)))
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.setFrameOrigin(NSPoint(x: -30000, y: -30000))
            window.orderFrontRegardless()
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            if let image = composited(window), let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("window-real-chrome-\(dark ? "dark" : "light").png"))
            }
            window.orderOut(nil); window.close()
        }
        if only?.contains("live-overlay") == true { live(folder) }
        print("Wrote \((try? FileManager.default.contentsOfDirectory(atPath: folder.path).count) ?? 0) pictures to \(folder.path)")
        exit(0)
    }

    /// `--only=live-overlay`: the real overlay window in its real place for a moment, growing and shrinking. Its upper edge must stay still.
    private static func live(_ folder: URL) {
        final class Now: ObservableObject { @Published var state: HUDState; init(_ s: HUDState) { state = s } }
        struct Root: View { @ObservedObject var now: Now; let meter: VoiceMeter; var body: some View { Overlay(state: now.state, meter: meter) } }
        func state(_ status: String, question: String? = nil, listening: Bool = false, running: Bool = false) -> HUDState {
            HUDState(status: status, question: question, listening: listening, handsFree: false, running: running, rows: [], talkKey: "right ⌥")
        }
        let now = Now(state("Listening", listening: true)), panel = makeOverlayPanel(Root(now: now, meter: VoiceMeter()))
        panel.ignoresMouseEvents = true
        let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        func hang() { panel.setFrameOrigin(Overlay.origin(panel.frame.size, in: area)) }
        let watch = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: panel, queue: nil) { _ in MainActor.assumeIsolated { hang() } }
        defer { NotificationCenter.default.removeObserver(watch); panel.orderOut(nil) }
        panel.layoutIfNeeded(); hang(); panel.orderFrontRegardless()
        let steps = [("listening", now.state), ("words", state("open Notes and make a new note called groceries", listening: true)), ("working", state("Opening Notes", running: true)),
                     ("question", state("", question: "Send this email to Sam now?", running: true)), ("answer", state("Your next meeting is the design review with Sam and Anna at three."))]
        for (name, s) in steps {
            now.state = s
            var tops = Set<Int>(), middles = Set<Int>()
            for _ in 0..<12 { RunLoop.current.run(until: Date().addingTimeInterval(0.05)); tops.insert(Int(panel.frame.maxY.rounded())); middles.insert(Int(panel.frame.midX.rounded())) }
            print("live \(name): size \(Int(panel.frame.width))x\(Int(panel.frame.height)), upper edge \(tops.sorted()), middle \(middles.sorted()), orb starts \(Int(area.maxY - (panel.frame.maxY - Overlay.edge))) pt under the menu bar, screen middle \(Int(area.midX))")
            if let image = composited(panel), let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) { try? png.write(to: folder.appendingPathComponent("live-overlay-\(name).png")) }
        }
    }

    /// Draws in a window far off every screen, so the owner never sees it.
    private static func shot(_ view: AnyView, to file: URL, dark: Bool) {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
        host.appearance = appearance
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(x: -30000, y: -30000, width: size.width, height: size.height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = host
        window.setFrame(NSRect(x: -30000, y: -30000, width: size.width, height: size.height), display: true)
        window.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        host.layoutSubtreeIfNeeded()
        // The window server has the finished window, shadows and all, so ask it first. Our own window needs no permission.
        if let image = composited(window), let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: file)
        } else if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: file)
        }
        window.orderOut(nil)
        window.close()
    }

    /// CGWindowListCreateImage is hidden from Swift on new SDKs, so it is looked up by name.
    private static func composited(_ window: NSWindow) -> CGImage? {
        typealias Grab = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let handle = dlopen(nil, RTLD_NOW), let symbol = dlsym(handle, "CGWindowListCreateImage") else { return nil }
        let grab = unsafeBitCast(symbol, to: Grab.self)
        // .optionIncludingWindow, .boundsIgnoreFraming | .bestResolution
        return grab(.null, 1 << 3, UInt32(window.windowNumber), 1 << 0 | 1 << 3)?.takeRetainedValue()
    }
}
