import AppKit
import SwiftUI
import WidgetCore
import WidgetRuntime

/// The "New Widget" window: templates on the left, preview in the middle, settings on the right.
struct WidgetEditorView: View {
    @ObservedObject var model: WidgetEditorModel
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                gallery.frame(width: 230)
                Divider()
                PreviewArea(model: model).frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                EditorSettings(model: model).frame(width: 300)
            }
            Divider()
            bottomBar
        }
        .frame(minWidth: 920, minHeight: 560)
    }

    private var gallery: some View {
        let selection = Binding<String?>(
            get: { model.template.id },
            set: { id in
                if let id, id != model.template.id, let new = WidgetTemplate.all.first(where: { $0.id == id }) {
                    model.select(new)
                }
            })
        return List(WidgetTemplate.all, selection: selection) { template in
            HStack(spacing: 10) {
                Image(systemName: template.symbol)
                    .font(.system(size: 16))
                    .frame(width: 24)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(template.title).fontWeight(.medium)
                    Text(template.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.vertical, 3)
            .tag(template.id)
            .accessibilityElement(children: .combine)
        }
        .listStyle(.sidebar)
    }

    private var bottomBar: some View {
        HStack {
            if let message = model.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
            Spacer()
            Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
            Button("Add to Desktop", action: onSave)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canSave)
        }
        .padding(12)
    }
}

// MARK: - Preview

private struct PreviewArea: View {
    @ObservedObject var model: WidgetEditorModel

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    Group {
                        if let preview = model.preview {
                            WidgetPreviewHost(definition: model.definition,
                                              theme: WidgetTheme(global: model.globalConfig, definition: model.definition),
                                              store: preview.store, widgetFile: preview.file)
                        }
                    }
                    .padding(24)
                    .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
                }
            }
            // A colorful backdrop, so glass and transparent backgrounds can be judged.
            .background(LinearGradient(colors: [Color(red: 0.16, green: 0.27, blue: 0.48),
                                                Color(red: 0.45, green: 0.31, blue: 0.55),
                                                Color(red: 0.85, green: 0.52, blue: 0.42)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            if model.isAskingForLiveData {
                HStack {
                    Text(model.template.dataSource?.notice ?? "")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Show Live Data") { model.allowLiveData() }
                }
                .padding(12)
            } else if let preview = model.preview {
                PreviewError(store: preview.store)
            }
        }
    }
}

/// The preview script's error, when it has one.
private struct PreviewError: View {
    @ObservedObject var store: WidgetStateStore

    var body: some View {
        if let error = store.lastError {
            Label(error, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
        }
    }
}

/// Draws a widget the way the desktop does, with its own light or dark appearance.
private struct WidgetPreviewHost: NSViewRepresentable {
    let definition: WidgetDefinition
    let theme: WidgetTheme
    let store: WidgetStateStore
    let widgetFile: URL

    func makeNSView(context: Context) -> NSHostingView<AnyView> {
        NSHostingView(rootView: content)
    }

    func updateNSView(_ view: NSHostingView<AnyView>, context: Context) {
        view.appearance = theme.appearance
        view.rootView = content
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSHostingView<AnyView>, context: Context) -> CGSize? {
        nsView.fittingSize
    }

    private var content: AnyView {
        AnyView(WidgetView(definition: definition, store: store, theme: theme, widgetFile: widgetFile)
            // A new template starts from scratch instead of animating from the previous one.
            .id(ObjectIdentifier(store))
            .environment(\.materialBlendsWithinWindow, true))
    }
}

// MARK: - Settings

private struct EditorSettings: View {
    @ObservedObject var model: WidgetEditorModel

    var body: some View {
        Form {
            if let source = model.template.dataSource,
               !source.options.isEmpty || (source.notice != nil && !model.isAskingForLiveData) {
                Section("Data") {
                    ForEach(source.options) { option in
                        TextField(option.title, text: value(of: option))
                            .onSubmit { model.reloadPreview() }
                    }
                    if let problem = model.optionProblem {
                        Text(problem).font(.caption).foregroundStyle(.red)
                    } else if model.isPreviewOutdated {
                        Button("Update Preview") { model.reloadPreview() }
                    }
                    // While the preview is asking for consent, it shows the notice itself.
                    if let notice = source.notice, !model.isAskingForLiveData {
                        Text(notice).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section("Appearance") {
                LabeledContent("Size") {
                    HStack {
                        Slider(value: $model.customization.scale, in: WidgetCustomization.scaleRange)
                            .accessibilityLabel("Size")
                        Text("\(Int((model.customization.scale * 100).rounded()))%")
                            .monospacedDigit().frame(width: 42, alignment: .trailing)
                    }
                }
                Picker("Background", selection: backgroundKind) {
                    ForEach(BackgroundKind.allCases) { Text($0.rawValue).tag($0) }
                }
                if case .color = model.customization.background {
                    ColorPicker("Background color", selection: backgroundColor)
                }
                if model.customization.background != .none {
                    LabeledContent("Corners") {
                        Slider(value: $model.customization.cornerRadius, in: 0...40)
                            .accessibilityLabel("Corner radius")
                    }
                }
                Toggle("Custom accent color", isOn: usesAccent)
                if model.customization.accent != nil {
                    ColorPicker("Accent color", selection: accentColor, supportsOpacity: false)
                }
            }

            Section("Position on screen") {
                PositionPicker(position: $model.customization.position)
                if ![.topCenter, .center, .bottomCenter].contains(model.customization.position) {
                    distance("From the side", $model.customization.horizontalDistance)
                }
                if ![.leftCenter, .center, .rightCenter].contains(model.customization.position) {
                    distance("From top or bottom", $model.customization.verticalDistance)
                }
            }

            Section("Name") {
                TextField("Name", text: $model.customization.name).labelsHidden()
                if let problem = model.nameProblem {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func value(of option: DataOption) -> Binding<String> {
        Binding(get: { model.values[option.id] ?? option.defaultValue },
                set: { model.values[option.id] = $0 })
    }

    private func distance(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = $0.rounded() }), in: 0...600)
                    .accessibilityLabel(title)
                Text("\(Int(value.wrappedValue))").monospacedDigit().frame(width: 32, alignment: .trailing)
            }
        }
    }

    private enum BackgroundKind: String, CaseIterable, Identifiable {
        case original = "As designed", darkGlass = "Dark glass", lightGlass = "Light glass",
             color = "Color", none = "None"
        var id: Self { self }
    }

    private var backgroundKind: Binding<BackgroundKind> {
        Binding(
            get: {
                switch model.customization.background {
                case .original: return .original
                case .darkGlass: return .darkGlass
                case .lightGlass: return .lightGlass
                case .color: return .color
                case .none: return BackgroundKind.none
                }
            },
            set: { kind in
                switch kind {
                case .original: model.customization.background = .original
                case .darkGlass: model.customization.background = .darkGlass
                case .lightGlass: model.customization.background = .lightGlass
                case .color: model.customization.background = .color(.rgba(red: 0.12, green: 0.16, blue: 0.23, alpha: 0.9))
                case .none: model.customization.background = WidgetCustomization.Background.none
                }
            })
    }

    private var backgroundColor: Binding<Color> {
        Binding(
            get: {
                if case .color(let fixed) = model.customization.background { return Color(fixed) }
                return .black
            },
            set: { if let fixed = FixedColor($0) { model.customization.background = .color(fixed) } })
    }

    private var usesAccent: Binding<Bool> {
        Binding(get: { model.customization.accent != nil },
                set: { model.customization.accent = $0 ? FixedColor(Color.orange) : nil })
    }

    private var accentColor: Binding<Color> {
        Binding(get: { model.customization.accent.map { Color($0) } ?? .orange },
                set: { if let fixed = FixedColor($0) { model.customization.accent = fixed } })
    }
}

/// A 3×3 grid standing for the screen.
private struct PositionPicker: View {
    @Binding var position: WidgetAnchor

    private static let rows: [[(anchor: WidgetAnchor, name: String)]] = [
        [(.topLeft, "Top left"), (.topCenter, "Top center"), (.topRight, "Top right")],
        [(.leftCenter, "Middle left"), (.center, "Center"), (.rightCenter, "Middle right")],
        [(.bottomLeft, "Bottom left"), (.bottomCenter, "Bottom center"), (.bottomRight, "Bottom right")],
    ]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Self.rows.indices, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(Self.rows[row], id: \.anchor) { cell in
                        let selected = position == cell.anchor
                        Button { position = cell.anchor } label: {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(selected ? Color.accentColor : Color.primary.opacity(0.12))
                                .frame(width: 44, height: 28)
                        }
                        .buttonStyle(.plain)
                        .help(cell.name)
                        .accessibilityLabel(cell.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private extension Color {
    init(_ fixed: FixedColor) {
        if case .rgba(let r, let g, let b, let a) = fixed {
            self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
        } else {
            self = .accentColor
        }
    }
}

private extension FixedColor {
    /// The color as 8-bit sRGB, which is what a widget file can hold.
    init?(_ color: Color) {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Double { (min(max(Double(v), 0), 1) * 255).rounded() / 255 }
        self = .rgba(red: byte(c.redComponent), green: byte(c.greenComponent),
                     blue: byte(c.blueComponent), alpha: byte(c.alphaComponent))
    }
}
