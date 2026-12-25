import AppKit
import DiveCore
import SwiftUI

/// The floating overlay under the notch: the orb shows the state, the bubble under it says what Sthyra hears or does.
/// What Sthyra says back stands in a dark bubble, so its words never look like the owner's.
struct Overlay: View {
    let state: HUDState
    /// Not observed here: only the orb redraws on each meter tick.
    let meter: VoiceMeter
    var reply: (Bool) -> Void = { _ in }
    /// False while the overlay is hidden, so a hidden orb costs nothing.
    var visible = true
    @Environment(\.accessibilityReduceMotion) private var still

    /// Empty room around the overlay for its shadows.
    static let edge: CGFloat = 30
    static let orb: CGFloat = 68
    /// How far the bubble reaches up over the orb.
    static let overlap: CGFloat = 9

    /// Top centre, just under the menu bar and the notch. `area` is the screen without the menu bar and the Dock.
    static func origin(_ size: CGSize, in area: CGRect) -> CGPoint { CGPoint(x: area.midX - size.width / 2, y: area.maxY - size.height + edge - 6) }

    private var says: Bool { state.phase == .message }

    var body: some View {
        VStack(spacing: -Self.overlap) {
            OverlayOrb(phase: state.phase, meter: meter, still: still || !visible)
            bubble
        }
        .padding(Self.edge)
        .animation(still ? nil : .spring(response: 0.36, dampingFraction: 0.84), value: state)
        .fixedSize()
    }

    private var bubble: some View {
        HStack(alignment: .center, spacing: Space.m + 2) {
            VStack(alignment: .leading, spacing: 3) {
                Text(state.shown)
                    .font(.system(size: 15, weight: .medium))
                    .lineLimit(state.phase == .question ? nil : 3)
                    // Live words keep the newest end in view; anything else loses its middle, never its end.
                    .truncationMode(state.phase == .listening ? .head : .middle)
                    .fixedSize(horizontal: false, vertical: true)
                if let hint = state.hint {
                    Text(hint).font(.system(size: 12)).foregroundStyle(Color.quiet)
                }
                if !state.rows.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(state.rows) { row in
                            HStack(spacing: 7) {
                                Circle().fill(Color.dive).frame(width: 5, height: 5).accessibilityHidden(true)
                                Text(row.text).font(.system(size: 12.5)).foregroundStyle(Color.quiet).lineLimit(1).truncationMode(.middle)
                            }
                        }
                    }.padding(.top, 4)
                }
            }
            .frame(maxWidth: 400, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibleText)
            .accessibilityAddTraits(.updatesFrequently)
            trailing
        }
        .padding(.leading, 20).padding(.trailing, state.phase == .question || state.phase == .working ? 9 : 20).padding(.vertical, 9)
        .frame(minHeight: 46)
        .foregroundStyle(says ? Color.ivory : Color.ink)
        .raised(RoundedRectangle(cornerRadius: 23, style: .continuous), .floating, fill: says ? .answer : .surface)
    }

    @ViewBuilder private var trailing: some View {
        switch state.phase {
        case .question:
            HStack(spacing: 7) {
                // The overlay never becomes the key window, so system button styles would look switched off. These look the same always.
                Button { reply(false) } label: { Text("No").frame(minWidth: 42) }.buttonStyle(SoftButton()).accessibilityHint("Escape also says no")
                Button { reply(true) } label: { Text("Yes").frame(minWidth: 42) }.buttonStyle(MainButton())
            }
        case .working:
            // Not a button: while work runs the overlay lets clicks through, so Sthyra's own clicks reach the app
            // under it. A click here still lands on the Mac and stops the work, as any click or key press does.
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous).frame(width: 10, height: 10)
                Text("esc").font(.system(size: 11.5, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 11).frame(height: 28)
            .carved(Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Press Escape, any key or click to stop")
        default: EmptyView()
        }
    }

    private var accessibleText: String {
        var parts = ["Sthyra", state.title]
        if let hint = state.hint { parts.append(hint) }
        parts += state.rows.map(\.text)
        return parts.joined(separator: ". ")
    }
}

/// The orb, fed by the microphone level.
private struct OverlayOrb: View {
    let phase: HUDState.Phase
    @ObservedObject var meter: VoiceMeter
    let still: Bool
    var body: some View {
        Orb(mood: mood, size: Overlay.orb, levels: phase == .listening || phase == .handsFree ? Array(meter.samples.suffix(5)) : [], moving: !still, floats: true)
            .animation(still ? nil : .linear(duration: 0.08), value: meter.samples)
    }
    private var mood: Orb.Mood {
        switch phase {
        case .listening: .hearing
        case .handsFree: .openMic
        case .working: .working
        case .question: .asking
        case .stopped: .stopped
        case .message: .calm
        }
    }
}

/// The window of the overlay: above everything, on every space, and it never takes the keyboard.
@MainActor func makeOverlayPanel<V: View>(_ root: V) -> NSPanel {
    let host = NSHostingController(rootView: root)
    host.sizingOptions = .preferredContentSize
    let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.contentViewController = host
    panel.level = .statusBar
    panel.backgroundColor = .clear
    panel.isOpaque = false
    // The overlay draws its own shadows.
    panel.hasShadow = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    return panel
}
