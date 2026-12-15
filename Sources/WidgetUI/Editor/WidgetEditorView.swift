import AppKit
import SwiftUI
import WidgetCore
import WidgetRuntime

/// The editor window: templates or elements on the left, preview in the middle, settings on the right.
struct WidgetEditorView: View {
    @ObservedObject var model: WidgetEditorModel
    let onSave: () -> Void
    let onCancel: () -> Void

    private enum Panel: String, CaseIterable, Titled {
        case element, widget
        var title: String { self == .element ? L("Element") : L("Widget") }
    }
    /// A new widget is made in two steps: the template, then everything else.
    private enum Step { case choose, customize }

    @State private var step: Step
    @State private var panel = Panel.element
    /// A template waiting for the user to agree to lose their changes. The inner `nil` is the blank one.
    @State private var pending: WidgetTemplate??

    init(model: WidgetEditorModel, onSave: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.model = model
        self.onSave = onSave
        self.onCancel = onCancel
        // There is no template to choose for a widget that exists.
        _step = State(initialValue: model.original == nil ? .choose : .customize)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if step == .choose {
                    gallery.frame(width: 260)
                } else {
                    ElementsSidebar(model: model).frame(width: 240)
                }
                Divider()
                PreviewArea(model: model, highlightsSelection: step == .customize).frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                if step == .customize {
                    Divider()
                    VStack(spacing: 0) {
                        switcher(L("Right panel"), Panel.allCases, $panel)
                        if panel == .element {
                            ElementInspector(model: model)
                        } else {
                            EditorSettings(model: model)
                        }
                    }
                    .frame(width: 300)
                }
            }
            Divider()
            bottomBar
        }
        .frame(minWidth: 940, minHeight: 580)
        .confirmationDialog(L("Start over from another template?"),
                            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button(L("Discard My Changes"), role: .destructive) {
                if let pending { model.select(pending) }
                pending = nil
            }
            Button(L("Cancel"), role: .cancel) { pending = nil }
        } message: {
            Text(L("The changes you made to the elements will be lost."))
        }
    }

    private func switcher<Value: Titled & Hashable>(_ title: String, _ values: [Value],
                                                    _ selection: Binding<Value>) -> some View {
        Picker(title, selection: selection) {
            ForEach(values, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(8)
    }

    private static let blankID = "blank"

    private var gallery: some View {
        let selection = Binding<String?>(
            get: { model.template?.id ?? Self.blankID },
            set: { id in
                // The list sets this while it is being updated, when nothing may change yet.
                DispatchQueue.main.async {
                    guard let id, id != model.template?.id ?? Self.blankID else { return }
                    let new = WidgetTemplate.all.first { $0.id == id }
                    if model.hasEdits { pending = .some(new) } else { model.select(new) }
                }
            })
        return List(selection: selection) {
            galleryRow(L("Blank widget"), L("Build it element by element"), "plus.square.dashed")
                .tag(Self.blankID)
            ForEach(WidgetTemplate.all) { template in
                galleryRow(template.title, template.summary, template.symbol).tag(template.id)
            }
        }
        .listStyle(.sidebar)
    }

    private func galleryRow(_ title: String, _ summary: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .frame(width: 24)
                .modifier(SidebarIconColor())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.medium)
                Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private var saveTitle: String {
        guard let original = model.original else { return L("Add to Desktop") }
        return original.canOverwrite ? L("Save") : L("Save a Copy")
    }

    private var bottomBar: some View {
        HStack {
            if step == .choose {
                Spacer()
                Button(L("Cancel"), action: onCancel).keyboardShortcut(.cancelAction)
                Button(L("Customize")) { step = .customize }.keyboardShortcut(.defaultAction)
            } else {
                customizeButtons
            }
        }
        .padding(12)
    }

    private var customizeButtons: some View {
        HStack {
            if model.original == nil {
                Button { step = .choose } label: { Label(L("Templates"), systemImage: "chevron.left") }
                    .help(L("Back to the templates"))
            }
            ControlGroup {
                Button { model.undo() } label: { Label(L("Undo"), systemImage: "arrow.uturn.backward") }
                    .disabled(!model.canUndo)
                    .help(L("Undo (⌘Z)"))
                Button { model.redo() } label: { Label(L("Redo"), systemImage: "arrow.uturn.forward") }
                    .disabled(!model.canRedo)
                    .help(L("Redo (⇧⌘Z)"))
            }
            .labelStyle(.iconOnly)
            .fixedSize()
            if let original = model.original, !original.canOverwrite,
               model.errorMessage == nil, model.layoutProblem == nil {
                Text(L("%@ was written by hand, so it stays as it is. The copy takes its place on the desktop.",
                       WidgetLayout.label(original.file)))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let message = model.errorMessage ?? model.layoutProblem {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
            Spacer()
            Button(L("Cancel"), action: onCancel).keyboardShortcut(.cancelAction)
            Button(saveTitle, action: onSave)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canSave)
        }
    }
}

// MARK: - Preview

private struct PreviewArea: View {
    @ObservedObject var model: WidgetEditorModel
    /// Outlines the selected element, which only makes sense once the elements are shown.
    let highlightsSelection: Bool

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    Group {
                        if let preview = model.preview {
                            let host = host(for: model.definition, preview: preview)
                            host
                                .padding(PreviewResizer.room)
                                .overlay { PreviewResizer(model: model) { contentSize(preview: preview) } }
                        }
                    }
                    .padding(24 - PreviewResizer.room)
                    .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
                    // An empty spot of the canvas selects nothing.
                    .contentShape(Rectangle())
                    .onTapGesture { if highlightsSelection { model.deselect() } }
                }
            }
            .background(CanvasGrid())
            if model.isAskingForLiveData {
                HStack {
                    Text(model.consentNotice)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(L("Show Live Data")) { model.allowLiveData() }
                }
                .padding(12)
            } else if let preview = model.preview {
                PreviewError(store: preview.store)
            }
        }
    }

    private func host(for definition: WidgetDefinition, preview: WidgetEditorModel.Preview) -> WidgetPreviewHost {
        WidgetPreviewHost(definition: definition,
                          theme: WidgetTheme(global: model.globalConfig, definition: definition),
                          store: preview.store, widgetFile: preview.file,
                          pictures: model.pictures.waiting,
                          highlighted: highlightsSelection && !model.isDeselected ? model.selection : nil)
    }

    /// How big the widget is when both its sides follow the content.
    private func contentSize(preview: WidgetEditorModel.Preview) -> CGSize {
        var definition = model.definition
        definition.layout.style.width = nil
        definition.layout.style.height = nil
        let size = host(for: definition, preview: preview).fittingSize
        let shadow = definition.layout.shadowMargins
        return CGSize(width: size.width - shadow.leading - shadow.trailing,
                      height: size.height - shadow.top - shadow.bottom)
    }
}

/// A dark canvas with a grid, as in design tools.
private struct CanvasGrid: View {
    private static let step: CGFloat = 20

    var body: some View {
        Canvas { context, size in
            // Every fifth line is a little stronger, which helps to judge sizes.
            var fine = Path(), strong = Path()
            func add(_ index: Int, _ from: CGPoint, _ to: CGPoint) {
                if index.isMultiple(of: 5) {
                    strong.move(to: from); strong.addLine(to: to)
                } else {
                    fine.move(to: from); fine.addLine(to: to)
                }
            }
            for (index, x) in stride(from: 0.5, to: size.width, by: Self.step).enumerated() {
                add(index, CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height))
            }
            for (index, y) in stride(from: 0.5, to: size.height, by: Self.step).enumerated() {
                add(index, CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y))
            }
            context.stroke(fine, with: .color(.white.opacity(0.05)), lineWidth: 1)
            context.stroke(strong, with: .color(.white.opacity(0.1)), lineWidth: 1)
        }
        // Darker than a dark glass widget, so its edges show.
        .background(Color(white: 0.07))
        .accessibilityHidden(true)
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
    let pictures: [String: URL]
    var highlighted: LayoutPath?

    /// The size it takes, measured without showing it.
    var fittingSize: CGSize { NSHostingView(rootView: content).fittingSize }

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
            .environment(\.materialBlendsWithinWindow, true)
            .environment(\.pictureOverrides, pictures)
            .environment(\.highlightedElement, highlighted))
    }
}

// MARK: - Settings

private struct EditorSettings: View {
    @State private var choosingEvents = false
    @ObservedObject var model: WidgetEditorModel

    private static let noData = "none"
    private static let templateData = "template"
    private static let scriptData = "script"

    private var dataChoice: Binding<String> {
        Binding(
            get: {
                if model.customScript != nil { return Self.scriptData }
                return model.dataSource?.id ?? (model.base.source == nil ? Self.noData : Self.templateData)
            },
            set: { id in
                if id == Self.scriptData {
                    // After the menu has closed.
                    DispatchQueue.main.async { chooseScript() }
                } else if id == Self.templateData {
                    model.restoreOwnData()
                } else {
                    model.setDataSource(DataCatalog.source(id))
                }
            })
    }

    var body: some View {
        Form {
            Section(L("Name")) {
                TextField(L("Name"), text: $model.customization.name)
                    .labelsHidden()
                    // Renaming would leave the old file behind.
                    .disabled(model.original?.canOverwrite == true)
                if let problem = model.nameProblem {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }

            Section(L("Data")) {
                Picker(L("Show"), selection: dataChoice) {
                    Text(L("No data")).tag(Self.noData)
                    ForEach(DataCatalog.all) { Text($0.title).tag($0.id) }
                    Divider()
                    Text(L("My own script…")).tag(Self.scriptData)
                    // A template or widget with a script of its own, outside the catalog.
                    if model.hasOwnData {
                        Text(model.original == nil ? L("The template's own") : L("Its own script")).tag(Self.templateData)
                    }
                }
                if let script = model.customScript { scriptSettings(script) }
                if let source = model.dataSource {
                    ForEach(source.options) { option in
                        TextField(option.title, text: value(of: option))
                            .onSubmit { model.reloadPreview() }
                    }
                    if let problem = model.optionProblem {
                        Text(problem).font(.caption).foregroundStyle(.red)
                    } else if model.isPreviewOutdated {
                        Button(L("Update Preview")) { model.reloadPreview() }
                    }
                    // While the preview is asking for consent, it shows the notice itself.
                    if let notice = source.notice, !model.isAskingForLiveData {
                        Text(notice).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            if let source = model.base.source { updates(source) }

            Section(L("Dimensions")) {
                dimension(fixed: L("Fixed width"), points: L("Width in points"), \.width, start: 220)
                dimension(fixed: L("Fixed height"), points: L("Height in points"), \.height, start: 140)
            }

            Section(L("Appearance")) {
                SliderRow(L("Size"), value: sizePercent,
                          in: (WidgetCustomization.scaleRange.lowerBound * 100)...(WidgetCustomization.scaleRange.upperBound * 100),
                          step: 1, unit: "%")
                Picker(L("Background"), selection: backgroundKind) {
                    ForEach(BackgroundKind.allCases) { Text($0.title).tag($0) }
                }
                if case .color = model.customization.background {
                    ColorPicker(L("Background color"), selection: backgroundColor)
                }
                if model.customization.background != .none {
                    SliderRow(L("Corners"), value: $model.customization.cornerRadius, in: 0...40, step: 1)
                }
                Toggle(L("Custom accent color"), isOn: usesAccent)
                if model.customization.accent != nil {
                    ColorPicker(L("Accent color"), selection: accentColor, supportsOpacity: false)
                }
            }

            Section(L("Position on screen")) {
                PositionPicker(position: $model.customization.position)
                if ![.topCenter, .center, .bottomCenter].contains(model.customization.position) {
                    distance(L("From the side"), $model.customization.horizontalDistance)
                }
                if ![.leftCenter, .center, .rightCenter].contains(model.customization.position) {
                    distance(L("From top or bottom"), $model.customization.verticalDistance)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private func scriptSettings(_ script: CustomScript) -> some View {
        LabeledContent(L("File")) {
            HStack {
                Text(script.name).lineLimit(1).truncationMode(.middle).help(script.file.path)
                Button(L("Change…")) { chooseScript() }
            }
        }
        DisclosureGroup(L("Advanced")) {
            // Read by itself as JSON or name=value lines; these are for the other ways to print.
            Picker(L("It prints"), selection: Binding(get: { model.base.source?.format ?? .auto },
                                                   set: { model.setScript(format: $0) })) {
                Text(L("Automatic")).tag(SourceFormat.auto)
                Text(L("JSON")).tag(SourceFormat.json)
                Text(L("name=value lines")).tag(SourceFormat.keys)
                Text(L("Plain text")).tag(SourceFormat.text)
                Text(L("A list, one per line")).tag(SourceFormat.lines)
            }
        }
        Text(script.pathInWidgetFolder == nil
             ? L("A copy is saved with your widgets: later changes to the original file are not picked up.")
             : L("The script is in your widgets folder and is used from there."))
            .font(.caption).foregroundStyle(.secondary)
    }

    /// When the data is read again: every so often, and as soon as something happens.
    private func updates(_ source: SourceSpec) -> some View {
        Section(L("Updates")) {
            Picker(L("Run it every"), selection: Binding(get: { source.interval }, set: { model.setScript(interval: $0) })) {
                ForEach(Self.intervals, id: \.seconds) { Text($0.title).tag($0.seconds) }
                // An interval written by hand that the list does not have.
                if !source.on.isEmpty { Text(L("Never")).tag(SourceSpec.never) }
                if source.interval != SourceSpec.never,
                   !Self.intervals.contains(where: { $0.seconds == source.interval }) {
                    Text(L("%@ seconds", source.interval.formatted())).tag(source.interval)
                }
            }
            // Not LabeledContent: it moves a wide button to a line of its own.
            HStack {
                Text(L("Also update on")).fixedSize()
                Spacer(minLength: 8)
                Button { choosingEvents.toggle() } label: {
                    HStack(spacing: 4) {
                        Text(summary(of: source)).lineLimit(1).truncationMode(.middle)
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                }
                .help(summary(of: source))
                // Stays open while several are ticked, unlike a menu.
                .popover(isPresented: $choosingEvents, arrowEdge: .bottom) { eventChoices(source) }
            }
        }
    }

    private func summary(of source: SourceSpec) -> String {
        let names = source.on.map(\.title)
        if names.isEmpty { return L("Nothing") }
        return names.count > 2 ? L("%lld events", names.count) : names.formatted(.list(type: .and))
    }

    private func eventChoices(_ source: SourceSpec) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(SourceEvent.named, id: \.name) { event in
                Toggle(event.choice, isOn: listens(to: event))
            }
            // A watched file is a ticked box: unticking it takes it off the list.
            ForEach(watchedFiles(source), id: \.self) { path in
                Toggle(SourceEvent.file(path).choice, isOn: listens(to: .file(path)))
                    .help(path)
            }
            Divider()
            Button(L("Add a File or Folder…")) {
                choosingEvents = false
                chooseWatched()
            }
        }
        .toggleStyle(.checkbox)
        .padding(14)
    }

    private func watchedFiles(_ source: SourceSpec) -> [String] {
        source.on.compactMap { if case .file(let path) = $0 { path } else { nil } }
    }

    private func listens(to event: SourceEvent) -> Binding<Bool> {
        Binding(get: { model.base.source?.on.contains(event) ?? false }, set: { on in
            let others = (model.base.source?.on ?? []).filter { $0 != event }
            model.setEvents(on ? others + [event] : others)
        })
    }

    private func chooseWatched() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.message = L("The widget reads its data again when this changes.")
        if panel.runModal() == .OK, let url = panel.url { model.watch(url) }
    }

    private static var intervals: [(title: String, seconds: TimeInterval)] { [
        (L("Second"), 1), (L("5 seconds"), 5), (L("30 seconds"), 30), (L("Minute"), 60),
        (L("5 minutes"), 300), (L("15 minutes"), 900), (L("Hour"), 3600),
    ] }

    private func chooseScript() {
        let panel = NSOpenPanel()
        panel.message = L("Choose a script that prints your data")
        panel.prompt = L("Use Script")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let file = panel.url { model.useScript(file) }
    }

    private func value(of option: DataOption) -> Binding<String> {
        Binding(get: { model.values[option.id] ?? option.defaultValue },
                set: { model.values[option.id] = $0 })
    }

    /// A switch between "as big as the content" and an exact number of points.
    @ViewBuilder private func dimension(fixed: String, points: String, _ side: WritableKeyPath<Style, Double?>,
                                        start: Double) -> some View {
        Toggle(fixed, isOn: Binding(
            get: { model[size: side] != nil },
            set: { model[size: side] = $0 ? start : nil }))
        if let current = model[size: side] {
            TextField(points, value: Binding(get: { current }, set: { model[size: side] = $0 }),
                      format: .number)
        }
    }

    /// A widget can be dragged anywhere on the screen, so the sliders must reach that far.
    private static var farthest: Double {
        max(600, Double(NSScreen.screens.map(\.frame.width).max() ?? 0))
    }

    private func distance(_ title: String, _ value: Binding<Double>) -> some View {
        SliderRow(title, value: value, in: 0...Self.farthest, step: 1)
    }

    private var sizePercent: Binding<Double> {
        Binding(get: { (model.customization.scale * 100).rounded() },
                set: { model.customization.scale = $0 / 100 })
    }

    private enum BackgroundKind: String, CaseIterable, Identifiable {
        case original, darkGlass, lightGlass, color, none
        var id: Self { self }
        var title: String {
            switch self {
            case .original: return L("As designed")
            case .darkGlass: return L("Dark glass")
            case .lightGlass: return L("Light glass")
            case .color: return L("Color")
            case .none: return L("None")
            }
        }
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

    private static var rows: [[(anchor: WidgetAnchor, name: String)]] { [
        [(.topLeft, L("Top left")), (.topCenter, L("Top center")), (.topRight, L("Top right"))],
        [(.leftCenter, L("Middle left")), (.center, L("Center")), (.rightCenter, L("Middle right"))],
        [(.bottomLeft, L("Bottom left")), (.bottomCenter, L("Bottom center")), (.bottomRight, L("Bottom right"))],
    ] }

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

extension Color {
    /// The color of a fixed value; the system accent for the named ones.
    init(_ fixed: FixedColor) {
        if case .rgba(let r, let g, let b, let a) = fixed {
            self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
        } else {
            self = .accentColor
        }
    }
}

extension FixedColor {
    /// The color as 8-bit sRGB, which is what a widget file can hold.
    init?(_ color: Color) {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Double { (min(max(Double(v), 0), 1) * 255).rounded() / 255 }
        self = .rgba(red: byte(c.redComponent), green: byte(c.greenComponent),
                     blue: byte(c.blueComponent), alpha: byte(c.alphaComponent))
    }
}

/// A choice with the words the user reads for it.
private protocol Titled { var title: String { get } }
