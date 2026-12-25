import SwiftUI

// Buttons, switches, choices and fields, all made of the pieces in Relief.swift.

/// The look of a button in every size: it stands out of the sheet and sinks while it is held.
private struct Pressable: ViewModifier {
    let pressed: Bool, fill: Color, depth: Depth
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View {
        content
            .background { if pressed { Color.clear.carved(Capsule(), depth, fill: fill) } else { Color.clear.raised(Capsule(), depth, fill: fill) } }
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Capsule())
            .animation(.easeOut(duration: pressed ? 0.08 : 0.22), value: pressed)
    }
}

/// The main button of a group.
struct MainButton: ButtonStyle {
    var tint: Color? = nil
    @Environment(\.controlSize) private var controlSize
    func makeBody(configuration: Configuration) -> some View {
        let large = controlSize == .large
        configuration.label
            .font(.system(size: large ? 13.5 : 12.5, weight: .semibold)).lineLimit(1).fixedSize()
            .foregroundStyle(tint == nil ? Color.onDive : .white)
            .padding(.horizontal, large ? 20 : 14).padding(.vertical, large ? 9 : 6.5)
            .modifier(Pressable(pressed: configuration.isPressed, fill: tint ?? .dive, depth: .control))
    }
}

/// The words of a button that is not the main one.
private struct SoftLabel: ViewModifier {
    var pressed = false
    func body(content: Content) -> some View {
        content
            .font(.system(size: 12.5, weight: .medium)).lineLimit(1).fixedSize()
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 13).padding(.vertical, 6)
            .modifier(Pressable(pressed: pressed, fill: .surface, depth: .control))
    }
}

/// Every other button.
struct SoftButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.modifier(SoftLabel(pressed: configuration.isPressed)) }
}

/// A button that opens a menu. macOS keeps a menu's own look unless the label brings its look along.
struct SoftMenu<Items: View>: View {
    let title: String
    @ViewBuilder let items: Items
    init(_ title: String, @ViewBuilder items: () -> Items) { self.title = title; self.items = items() }
    var body: some View {
        Menu { items } label: {
            HStack(spacing: 6) {
                Text(title)
                Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .bold)).foregroundStyle(Color.dive).accessibilityHidden(true)
            }
            .modifier(SoftLabel())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}

/// A whole panel that can be pressed. `panel()` inside it sinks while it is held.
struct CardButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.sunk, configuration.isPressed)
            .animation(.easeOut(duration: configuration.isPressed ? 0.08 : 0.22), value: configuration.isPressed)
    }
}

/// On or off: a cap that slides in a groove, and the groove fills with the accent when it is on.
struct SlideSwitch: ToggleStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            // On, the cap takes the colour that shows on the accent. Not available: it loses its colour, and macOS dims the rest.
            Circle().fill(.clear).raised(Circle(), .small, fill: !enabled ? .surface : configuration.isOn ? .onDive : .knob).frame(width: 18, height: 18)
                .padding(3).frame(width: 44, height: 24, alignment: configuration.isOn ? .trailing : .leading)
                .carved(Capsule(), .control, fill: configuration.isOn ? .dive : .surface)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(still ? nil : .spring(response: 0.26, dampingFraction: 0.82), value: configuration.isOn)
        // VoiceOver meets the switch macOS knows.
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}

/// A few choices side by side in one groove. The chosen one stands out of it.
struct Segments<Value: Hashable>: View {
    let title: String, options: [Value]
    @Binding var selection: Value
    var large = false
    let label: (Value) -> String
    /// What VoiceOver says for a choice, when it is more than its label.
    var spoken: ((Value) -> String)?
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var still

    init(_ title: String, _ options: [Value], selection: Binding<Value>, large: Bool = false, label: @escaping (Value) -> String, spoken: ((Value) -> String)? = nil) {
        self.title = title; self.options = options; _selection = selection; self.large = large; self.label = label; self.spoken = spoken
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let chosen = option == selection
                Button { withAnimation(still ? nil : .spring(response: 0.34, dampingFraction: 0.86)) { selection = option } } label: {
                    Text(label(option)).font(.system(size: large ? 13 : 12.5, weight: chosen ? .semibold : .medium))
                        .foregroundStyle(chosen ? Color.ink : Color.quiet)
                        .padding(.horizontal, large ? 15 : 12).frame(height: large ? 28 : 24)
                        .background { if chosen { Color.clear.raised(Capsule(), .small).matchedGeometryEffect(id: "chosen", in: space) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken?(option) ?? label(option))
                .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(4)
        .carved(Capsule())
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// One choice out of a longer list: a button that shows the chosen one and opens the list.
struct PopUp<Value: Hashable, Choices: View>: View {
    let title: String, current: String
    @Binding var selection: Value
    @ViewBuilder let choices: Choices

    init(_ title: String, current: String, selection: Binding<Value>, @ViewBuilder choices: () -> Choices) {
        self.title = title; self.current = current; _selection = selection; self.choices = choices()
    }

    var body: some View {
        SoftMenu(current) { Picker(title, selection: $selection) { choices }.pickerStyle(.inline).labelsHidden() }
            .accessibilityLabel(title).accessibilityValue(current)
    }
}

/// A text field, carved into its panel. With `secret` the letters stay hidden.
/// It draws its own hint: macOS shows a prompt in a grey too faint to read here, and ignores a colour given to it.
struct Field: View {
    let title: String, hint: String, secret: Bool
    @Binding var text: String

    init(_ title: String, text: Binding<String>, hint: String) { self.title = title; self.hint = hint; secret = false; _text = text }
    init(_ title: String, secret: Binding<String>, hint: String) { self.title = title; self.hint = hint; self.secret = true; _text = secret }

    var body: some View {
        Group {
            if secret { SecureField(title, text: $text, prompt: Text("")) } else { TextField(title, text: $text, prompt: Text("")) }
        }
        .textFieldStyle(.plain)
        .background(alignment: .leading) {
            if text.isEmpty { Text(hint).foregroundStyle(Color.quiet).lineLimit(1).accessibilityHidden(true) }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .carved(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHint(text.isEmpty ? hint : "")
    }
}
