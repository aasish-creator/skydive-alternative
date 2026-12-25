import SwiftUI

/// Spacing, type and the rows and groups of every Sthyra screen. Change a value here, not in a view.
/// Colours and the raised and carved pieces are in Relief.swift, buttons and fields in Controls.swift.
enum Space {
    static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 26, xxl: CGFloat = 36
    /// Corner radius of a panel and of a small tile.
    static let card: CGFloat = 22, tile: CGFloat = 16
}

extension Font {
    static let pageTitle = Font.system(size: 34, weight: .semibold)
    static let rowTitle = Font.system(size: 13.5, weight: .medium)
    static let rowDetail = Font.system(size: 12)
    static let sectionTitle = Font.system(size: 13, weight: .semibold)
}

/// A line symbol in a small round well.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 32
    private var warns: Bool { symbol.hasPrefix("exclamationmark") }
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(warns ? Color.warn : Color.dive)
            .frame(width: size, height: size)
            .carved(Circle())
            .accessibilityHidden(true)
    }
}

/// A titled group of rows on one raised panel. Put a `RowDivider()` between rows.
///
/// To add a setting: put a `SettingRow` (or `ToggleRow`) inside the right `SettingsSection` of a page in
/// HomeWindow.swift. Each page lists its open slots in a comment.
struct SettingsSection<Content: View>: View {
    let title: String?
    var footer: String? = nil
    @ViewBuilder var content: Content

    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title; self.footer = footer; self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s + 2) {
            if let title { SectionTitle(title) }
            VStack(spacing: 0) { content }
                .panel()
            if let footer {
                Text(footer).font(.rowDetail).foregroundStyle(Color.quiet).padding(.horizontal, Space.l).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The words over a group.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.sectionTitle).foregroundStyle(Color.quiet).padding(.leading, Space.l).accessibilityAddTraits(.isHeader)
    }
}

/// The line engraved between two rows of a group. It starts where their words start: past the icon, if they have one.
struct RowDivider: View {
    var icon = true
    var body: some View { Groove().padding(.leading, icon ? 62 : Space.l).padding(.trailing, Space.l) }
}

/// One line in a settings group: icon, title, a short detail, and a control on the right.
struct SettingRow<Trailing: View>: View {
    let symbol: String, title: String
    var detail: String? = nil
    var badge: String? = nil
    @ViewBuilder var trailing: Trailing

    init(_ title: String, symbol: String, detail: String? = nil, badge: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title; self.symbol = symbol; self.detail = detail; self.badge = badge; self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.m + 2) {
            IconTile(symbol: symbol)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: Space.s - 2) {
                    Text(title).font(.rowTitle)
                    if let badge { Badge(badge) }
                }
                if let detail { Text(detail).font(.rowDetail).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            trailing
        }
        .padding(.horizontal, Space.l).padding(.vertical, 13)
        .frame(minHeight: 60)
    }
}

extension SettingRow where Trailing == EmptyView {
    init(_ title: String, symbol: String, detail: String? = nil, badge: String? = nil) {
        self.init(title, symbol: symbol, detail: detail, badge: badge) { EmptyView() }
    }
}

/// A setting that is on or off.
struct ToggleRow: View {
    let title: String, symbol: String
    var detail: String? = nil
    var badge: String? = nil
    @Binding var isOn: Bool
    var body: some View {
        SettingRow(title, symbol: symbol, detail: detail, badge: badge) {
            Toggle(title, isOn: $isOn)
                .accessibilityLabel(title).accessibilityHint(detail ?? "")
        }
    }
}

/// A small capsule label, such as "Beta".
struct Badge: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 7).padding(.vertical, 2.5)
            .foregroundStyle(Color.dive)
            .carved(Capsule(), .small)
    }
}

/// Something needs the owner: a line with an orange mark and one button.
struct Notice: View {
    let text: String
    var button: String? = nil
    var action: () -> Void = {}
    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.warn).accessibilityHidden(true)
            Text(text).font(.rowDetail).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            if let button { Button(button, action: action).buttonStyle(MainButton()) }
        }
        .padding(.horizontal, Space.l).padding(.vertical, Space.m)
        .background(Color.warn.opacity(0.10), in: RoundedRectangle(cornerRadius: Space.tile, style: .continuous))
        .panel(Space.tile)
        .accessibilityElement(children: .combine)
    }
}

/// A drawn keyboard key.
struct Keycap: View {
    let label: String
    var wide = false
    var size: CGFloat = 11.5
    init(_ label: String, wide: Bool = false, size: CGFloat = 11.5) { self.label = label; self.wide = wide; self.size = size }
    var body: some View {
        Text(label).font(.system(size: size, weight: .semibold, design: .rounded))
            .padding(.horizontal, size * (wide ? 0.75 : 0.5)).frame(minWidth: size * 1.9, minHeight: size * 1.9)
            .raised(RoundedRectangle(cornerRadius: size * 0.55, style: .continuous), size > 14 ? .control : .small)
            .accessibilityLabel(label == "⌥" ? "Option" : label)
    }
}

/// A labelled line inside a group, with a field and its buttons.
struct FieldRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content
    init(_ label: String, @ViewBuilder content: () -> Content) { self.label = label; self.content = content() }
    static var inset: CGFloat { 108 + Space.m + Space.l }
    var body: some View {
        HStack(spacing: Space.m) {
            Text(label).font(.rowTitle).frame(width: 108, alignment: .leading)
            content
        }
        .padding(.horizontal, Space.l).padding(.vertical, 11)
    }
}

/// Lays out small items left to right and wraps them onto new lines, like words.
struct Flow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: rows.map(\.width).max() ?? 0, height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
    }
    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var y = bounds.minY
        for row in arrange(bounds.width, subviews) {
            var x = bounds.minX
            for n in row.items {
                let size = subviews[n].sizeThatFits(.unspecified)
                subviews[n].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        for (n, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            if let last = rows.indices.last, rows[last].width + spacing + size.width <= width {
                rows[last].items.append(n); rows[last].width += spacing + size.width; rows[last].height = max(rows[last].height, size.height)
            } else { rows.append(([n], size.width, size.height)) }
        }
        return rows
    }
}
