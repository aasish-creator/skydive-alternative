import Foundation

/// The Claude models the owner can pick, for the Claude plan and for a Claude API key. The first one is the default for
/// quick requests, `hard` for hard ones. Each was tried through Claude Code on 2026-12-23 with ten real requests.
public struct ClaudeModel: Identifiable, Equatable, Sendable {
    public let id: String, name: String
    /// What it is like, in a few words for the window.
    public let note: String
    public init(id: String, name: String, note: String) { self.id = id; self.name = name; self.note = note }

    public static let quick = ClaudeModel(id: "claude-sonnet-5-6", name: "Sonnet 5.6", note: "Fast and exact")
    public static let hard = ClaudeModel(id: "claude-opus-5-6", name: "Opus 5.6", note: "Careful with long jobs")
    public static let current: [ClaudeModel] = [
        quick, hard,
        ClaudeModel(id: "claude-fable-5-2", name: "Fable 5.2", note: "The most capable, uses the most"),
        ClaudeModel(id: "claude-haiku-5-5", name: "Haiku 5.5", note: "Lightest, less exact"),
    ]
    /// Earlier models Anthropic still serves.
    public static let earlier: [ClaudeModel] = [
        ClaudeModel(id: "claude-sonnet-5-5", name: "Sonnet 5.5", note: "Earlier Sonnet"),
        ClaudeModel(id: "claude-opus-5-5", name: "Opus 5.5", note: "Earlier Opus"),
        ClaudeModel(id: "claude-fable-5-1", name: "Fable 5.1", note: "Earlier Fable"),
        ClaudeModel(id: "claude-opus-5", name: "Opus 5", note: "Earlier Opus"),
        ClaudeModel(id: "claude-sonnet-5", name: "Sonnet 5", note: "Earlier Sonnet"),
    ]

    public static func named(_ id: String) -> ClaudeModel? { (current + earlier).first { $0.id == id } }
    /// The name to show. A model this version does not know keeps its own id.
    public static func title(_ id: String) -> String { named(id)?.name ?? id }

    /// How a model is asked to answer at once. Some can skip thinking. The others always think, so they get the lowest effort.
    enum Haste: Equatable { case off([String: String]), low }
    static func haste(_ id: String) -> Haste {
        if id.hasPrefix("claude-haiku-") || id == "claude-sonnet-5" || id == "claude-opus-5" { return .off(["type": "disabled"]) }
        if id.hasPrefix("claude-sonnet-5-5") { return .off(["type": "between_tools"]) }
        return .low
    }
}
