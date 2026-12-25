import Foundation

/// The apps on this Mac by spoken name. Looks one folder deeper too, since Adobe and Maxon apps have a folder of their own.
public struct AppList: Sendable {
    public private(set) var index: [String: URL] = [:]
    public private(set) var names: [String] = []
    /// The names without their spaces, since speech splits them in other places: "text edit", "in design".
    public private(set) var joined: [String: URL] = [:]
    /// The names of apps that did not come with macOS.
    public private(set) var added: [String] = []
    /// How the names sound, for words that were heard a little wrong.
    public private(set) var sounds: [(sounds: [Character], value: URL)] = []

    /// Makers that people leave out: "Photoshop" is "Adobe Photoshop 2027".
    private static let makers = #"(?i)^(adobe|maxon|microsoft|google|autodesk|apple) "#
    /// Helpers that lie beside the real app. They are still found by their full name.
    private static let helpers = #"(?i)\b(uninstall\w*|installer|updater|crash reporter|helper|command ?line|render engine|team render \w+)\b"#

    /// The name without its year, and without its maker too.
    public static func short(_ name: String) -> [String] {
        let bare = name.replacingOccurrences(of: #" (cc )?(19|20)\d\d$"#, with: "", options: .regularExpression)
        return [bare, bare.replacingOccurrences(of: makers, with: "", options: .regularExpression)].filter { !$0.isEmpty && $0 != name }
    }

    /// `roots` are searched in order, so the first app of a name wins. In `deep` ones, folders are searched too.
    public init(roots: [URL], deep: Set<URL> = [], key: (String) -> String) {
        let fm = FileManager.default
        func list(_ folder: URL) -> [URL] {
            // The newest year first, so "Photoshop" is the newest one.
            ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
                .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
        }
        var found: [(name: String, shown: String, url: URL)] = []
        for root in roots {
            for item in list(root) {
                let inside = item.pathExtension != "app" && deep.contains(root) && item.lastPathComponent != "Utilities"
                    && (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
                for url in item.pathExtension == "app" ? [item] : inside ? list(item).filter({ $0.pathExtension == "app" && !$0.lastPathComponent.lowercased().hasPrefix("uninstall") }) : [] {
                    // The file FindMy.app is called "Find My" everywhere else.
                    var shown = fm.displayName(atPath: url.path)
                    if shown.hasSuffix(".app") { shown.removeLast(4) }
                    found.append((url.deletingPathExtension().lastPathComponent, shown, url))
                }
            }
        }
        for app in found {
            for name in [app.name, app.shown] where index[key(name)] == nil { index[key(name)] = app.url }
        }
        // A short name never takes the place of an app that is really called that.
        for app in found where app.name.range(of: Self.helpers, options: .regularExpression) == nil {
            names.append(app.shown)
            if !app.url.path.hasPrefix("/System/") { added.append(app.shown) }
            for s in Self.short(app.name) + Self.short(app.shown) where index[key(s)] == nil { index[key(s)] = app.url }
            for s in Set([app.name, app.shown] + Self.short(app.name) + Self.short(app.shown)) { hear(s, app.url) }
        }
        for (k, url) in index.sorted(by: { $0.key < $1.key }) where joined[k.filter { $0 != " " }] == nil { joined[k.filter { $0 != " " }] = url }
        names.sort()
    }

    /// Lets a name be found by its sound too.
    public mutating func hear(_ name: String, _ url: URL) { sounds.append((SoundAlike.sounds(name), url)) }

    /// The one app whose name sounds like the words. Nil when none or several do.
    public func alike(_ spoken: String) -> URL? { SoundAlike.best(spoken, among: sounds) }
}
