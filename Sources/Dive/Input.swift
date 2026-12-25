import AppKit
import DiveCore

/// The only place that creates mouse and keyboard events.
enum Input {
    /// Marks our own events so they are never mistaken for the owner taking over.
    static let tag = Int64.random(in: 1...Int64.max)
    static func isOurs(_ e: NSEvent) -> Bool { e.cgEvent?.getIntegerValueField(.eventSourceUserData) == tag }

    /// Told before each key press, so the talk shortcut can make way for the same keys.
    static var willPress: (UInt16, UInt) -> Void = { _, _ in }

    static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    /// With a process, only that app can get the keys, whatever comes to the front meanwhile.
    private static func post(_ events: CGEvent?..., to pid: pid_t? = nil) throws {
        let ready = events.compactMap { $0 }
        guard ready.count == events.count else { throw DiveError("macOS refused the input event.") }
        for e in ready {
            e.setIntegerValueField(.eventSourceUserData, value: tag)
            if let pid { e.postToPid(pid) } else { e.post(tap: .cghidEventTap) }
        }
    }

    /// Where Sthyra last put the pointer.
    private(set) static var left: CGPoint?
    /// The place the owner points at, or nil when the pointer is still where Sthyra left it.
    static var ownersPointer: CGPoint? { Aim.owners(pointer, left: left) }

    static func click(_ p: CGPoint, count: Int = 1, right: Bool = false) throws {
        left = p
        let button: CGMouseButton = right ? .right : .left
        for n in 1...count {
            let down = CGEvent(mouseEventSource: nil, mouseType: right ? .rightMouseDown : .leftMouseDown, mouseCursorPosition: p, mouseButton: button)
            let up = CGEvent(mouseEventSource: nil, mouseType: right ? .rightMouseUp : .leftMouseUp, mouseCursorPosition: p, mouseButton: button)
            for e in [down, up] { e?.flags = []; e?.setIntegerValueField(.mouseEventClickState, value: Int64(n)) }
            try post(down, up)
        }
    }

    /// One stroke: presses at the first place, moves through the others and lets go at the last.
    /// The button always comes up again. `letGo` says where, given the place it got to, when the stroke is stopped half way.
    static func drag(_ places: [CGPoint], stillOK: () throws -> Void, letGo: (CGPoint) async -> CGPoint) async throws {
        guard let first = places.first, places.count > 1 else { return }
        var at = first
        func send(_ type: CGEventType, _ p: CGPoint) throws {
            let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)
            e?.flags = []
            if type != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }
            // Some apps follow the moves and not the places.
            if type == .leftMouseDragged {
                e?.setIntegerValueField(.mouseEventDeltaX, value: Int64((p.x - at.x).rounded())); e?.setIntegerValueField(.mouseEventDeltaY, value: Int64((p.y - at.y).rounded()))
            }
            left = p; at = p
            try post(e)
        }
        try send(.mouseMoved, first)
        try send(.leftMouseDown, first)
        do {
            // Sliders and things that can be moved need a moment to notice the press, and the end of the move.
            try await sleepMS(30)
            for p in Stroke.path(places) { try stillOK(); try send(.leftMouseDragged, p); try await sleepMS(4) }
            try await sleepMS(30)
        } catch {
            let end = await letGo(at)
            try? send(.leftMouseDragged, end)
            try send(.leftMouseUp, end)
            if let miss = error as? Miss { throw Miss("\(miss.text) The drag stopped part way.") }
            throw error
        }
        try send(.leftMouseUp, at)
    }

    @MainActor static func key(_ keys: [String]) throws {
        guard let last = keys.last, let code = Keys.codes[last] else { throw DiveError("Unknown key.") }
        let map: [String: CGEventFlags] = ["cmd": .maskCommand, "ctrl": .maskControl, "option": .maskAlternate, "shift": .maskShift, "fn": .maskSecondaryFn]
        let flags = keys.dropLast().reduce(into: CGEventFlags()) { $0.formUnion(map[$1] ?? []) }
        let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true), up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
        down?.flags = flags; up?.flags = flags
        willPress(code, UInt(flags.rawValue))
        try post(down, up)
    }

    /// The volume and play keys of an Apple keyboard, which act on the Mac and never on the app in front.
    static func media(_ key: Media) throws {
        // The NX_KEYTYPE numbers in IOKit's ev_keymap.h.
        let code = switch key { case .louder: 0; case .quieter: 1; case .pause, .resume: 16; case .next: 17; case .previous: 18 }
        for _ in 0..<(key == .louder || key == .quieter ? 2 : 1) {
            for state in [0xA, 0xB] {
                let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0,
                                           windowNumber: 0, context: nil, subtype: 8, data1: code << 16 | state << 8, data2: -1)
                try post(e?.cgEvent)
            }
        }
    }

    /// Small groups keep typing fast and let a stop land between them.
    static func type(_ text: String, to pid: pid_t? = nil, stillOK: () throws -> Void) async throws {
        var group: [UInt16] = []
        func flush() throws {
            guard !group.isEmpty else { return }
            let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true), up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
            for e in [down, up] { e?.flags = []; e?.keyboardSetUnicodeString(stringLength: group.count, unicodeString: group) }
            try post(down, up, to: pid)
            group = []
        }
        for c in text {
            let units = Array(String(c).utf16)
            if group.count + units.count > 16 { try stillOK(); try flush(); try await sleepMS(4) }
            group += units
        }
        try stillOK()
        try flush()
    }

    /// A few pixels, for smooth reading.
    static func nudge(_ pixels: Int) throws {
        try post(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(-pixels), wheel2: 0, wheel3: 0))
    }

    static func aim(_ window: CGRect) throws {
        if !window.isInfinite, !window.contains(pointer) {
            let middle = CGPoint(x: window.midX, y: window.midY)
            left = middle
            try post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: middle, mouseButton: .left))
        }
    }

    static func scroll(_ lines: Int, in window: CGRect) async throws {
        try aim(window)
        var left = lines
        while left != 0 {
            try Task.checkCancellation()
            let part = max(-6, min(6, left))
            try post(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: Int32(-part), wheel2: 0, wheel3: 0))
            left -= part
            if left != 0 { try await sleepMS(8) }
        }
    }
}

/// Finds an installed app or a home folder by spoken name.
@MainActor final class Apps {
    /// `exact` is false when only the start of the name matched, or its sound. `heard` is true for the sound.
    typealias Hit = (url: URL, exact: Bool, heard: Bool)
    private var index: [String: URL] = [:], list = AppList(roots: [], key: \.searchKey)
    private(set) var names: [String] = []
    private static let home = FileManager.default.homeDirectoryForCurrentUser
    private static let roots = ["/System/Applications", "/System/Applications/Utilities", "/Applications", "/Applications/Utilities", home.path + "/Applications"].map { URL(fileURLWithPath: $0) }
    /// When each folder last changed, so a new app is found without reopening Sthyra.
    private var changed: [Date?] = []
    private let alias = ["settings": "system settings", "files": "finder", "chrome": "google chrome", "code": "visual studio code",
                         "vs code": "visual studio code", "brave": "brave browser", "edge": "microsoft edge", "word": "microsoft word", "excel": "microsoft excel"]

    init() { scan() }

    private static func dates() -> [Date?] { roots.map { try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date } }

    private func scan() {
        changed = Self.dates()
        let home = Self.home
        list = AppList(roots: Self.roots, deep: Set(Self.roots.filter { $0.lastPathComponent == "Applications" }), key: \.searchKey)
        index = list.index; names = list.names
        index["finder"] = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
        index["safari"] = index["safari"] ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari")
        for f in ["Desktop", "Downloads", "Documents", "Pictures", "Movies"] { index[f.lowercased()] = home.appendingPathComponent(f) }
        if let browser = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!) { index["browser"] = browser }
        for name in ["finder", "safari", "browser", "desktop", "downloads", "documents", "pictures", "movies"] { if let url = index[name] { list.hear(name, url) } }
        for (short, full) in alias { if let url = index[full] { list.hear(short, url) } }
    }

    /// Names for a speech service to expect, without makers and years: the running apps first, then the added ones, then Apple's.
    var spoken: [String] {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.localizedName)
        return (running + list.added + names).map { AppList.short($0).last ?? $0 }
    }

    /// "Find" may still become "Find My".
    func grows(_ spoken: String) -> Bool { let key = spoken.searchKey; return index.keys.contains { $0.hasPrefix(key + " ") } }

    func find(_ spoken: String) -> Hit? {
        if let hit = look(spoken), FileManager.default.fileExists(atPath: hit.url.path) { return hit }
        // Installed, moved or removed since the last look.
        guard changed != Self.dates() else { return nil }
        scan()
        return look(spoken)
    }

    /// The running app of that name, apart from Sthyra itself.
    func running(_ spoken: String) -> NSRunningApplication? {
        guard let id = find(spoken).flatMap({ Bundle(url: $0.url)?.bundleIdentifier }), id != Bundle.main.bundleIdentifier else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first
    }

    private func look(_ spoken: String) -> Hit? {
        let key = spoken.searchKey.replacingOccurrences(of: " folder", with: "")
        if let url = index[alias[key] ?? key] ?? list.joined[key.filter { $0 != " " }] { return (url, true, false) }
        let close = Set(index.filter { $0.key.hasPrefix(key + " ") }.values)
        if !close.isEmpty { return close.count == 1 ? close.first.map { ($0, false, false) } : nil }
        return list.alike(key).map { ($0, false, true) }
    }

    /// The browser in front, else the default one. An address such as spotify: belongs to its own app.
    func opener(_ page: URL, in browser: String?) -> URL? {
        browser.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) } ?? NSWorkspace.shared.urlForApplication(toOpen: page)
    }

    /// `fresh` opens a new window, because another request is using the one that is there.
    func open(_ page: URL, with app: URL, fresh: Bool = false) async throws {
        let ws = NSWorkspace.shared, config = NSWorkspace.OpenConfiguration()
        config.activates = true
        if fresh, let bundle = Bundle(url: app)?.bundleIdentifier {
            // Chromium browsers hand this to the copy that is already running.
            config.createsNewApplicationInstance = true
            config.arguments = ["--new-window", page.absoluteString]
            _ = try await ws.openApplication(at: app, configuration: config)
            for _ in 0..<100 where ws.frontmostApplication?.bundleIdentifier != bundle { try await sleepMS(20) }
            return
        }
        let running = try await ws.open([page], withApplicationAt: app, configuration: config)
        for _ in 0..<100 where !running.isActive { try await sleepMS(20) }
    }

    /// Returns once the app is in front, so the next scan reads the right window.
    func open(_ url: URL) async throws {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        if url.pathExtension == "app" {
            let app = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
            for _ in 0..<150 where !app.isActive { try await sleepMS(20) }
        } else { NSWorkspace.shared.open(url); try await sleepMS(250) }
    }
}
