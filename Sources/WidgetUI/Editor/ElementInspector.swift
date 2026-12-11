import SwiftUI
import UniformTypeIdentifiers
import WidgetCore

/// The settings of the selected element.
struct ElementInspector: View {
    @ObservedObject var model: WidgetEditorModel

    var body: some View {
        let node = model.selectedNode
        Form {
            Section(ElementType(of: node).title) { content(node) }
            if ElementType(of: node) != .spacer { spacing(node) }
        }
        .formStyle(.grouped)
        // Fields start fresh when another element is selected.
        .id(model.selection)
    }

    /// A binding to one part of the selected element. `build` puts the changed part back.
    private func bind<Spec>(_ spec: Spec, _ build: @escaping (Spec) -> LayoutNode.Kind) -> Binding<Spec> {
        let path = model.selection
        return Binding(get: { spec }, set: { new in
            guard model.selection == path else { return }
            var node = model.selectedNode
            node.kind = build(new)
            model.replaceSelected(with: node)
        })
    }

    private var style: Binding<LayoutNode> {
        let path = model.selection
        return Binding(get: { model.selectedNode },
                       set: { if model.selection == path { model.replaceSelected(with: $0) } })
    }

    @ViewBuilder private func content(_ node: LayoutNode) -> some View {
        switch node.kind {
        case .text(let s): text(bind(s) { .text($0) })
        case .icon(let s): icon(bind(s) { .icon($0) })
        case .bar(let s): bar(bind(s) { .bar($0) })
        case .gauge(let s): gauge(bind(s) { .gauge($0) })
        case .sparkline(let s): chart(bind(s) { .sparkline($0) })
        case .button(let s): ButtonSettings(spec: bind(s) { .button($0) }, source: model.elementData)
        case .field(let s): field(bind(s) { .field($0) })
        case .folder(let s): folder(bind(s) { .folder($0) })
        case .image(let s): image(bind(s) { .image($0) })
        case .list(let s): list(bind(s) { .list($0) })
        case .vstack(let s): stack(bind(s) { .vstack($0) }, isRow: false)
        case .hstack(let s): stack(bind(s) { .hstack($0) }, isRow: true)
        case .zstack(let s): layers(bind(s) { .zstack($0) })
        case .spacer:
            Text("Takes up the free space, pushing its neighbors apart.").foregroundStyle(.secondary)
        }
    }

    // MARK: Elements

    @ViewBuilder private func text(_ spec: Binding<TextSpec>) -> some View {
        TextField("Text", text: spec.value, axis: .vertical).lineLimit(1...4)
        let readable = model.availableFields.filter(\.isReadable)
        if !readable.isEmpty {
            Menu("Insert a value") {
                ForEach(readable) { field in
                    Button(field.title) {
                        let current = spec.wrappedValue.value
                        // The placeholder of a new element is replaced, anything else is kept.
                        spec.wrappedValue.value = current == "Text" || current.isEmpty ? field.text : "\(current) \(field.text)"
                    }
                }
            }
        }
        number("Text size", spec.font.size, in: 8...96)
        Picker("Weight", selection: spec.font.weight) {
            ForEach(FontWeight.allCases, id: \.self) { Text(weightName($0)).tag($0) }
        }
        Picker("Style", selection: spec.font.design) {
            Text("Normal").tag(FontDesign?.none)
            Text("Rounded").tag(FontDesign?.some(.rounded))
            Text("Monospaced").tag(FontDesign?.some(.monospaced))
            Text("Serif").tag(FontDesign?.some(.serif))
        }
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func icon(_ spec: Binding<IconSpec>) -> some View {
        TextField("Symbol name", text: spec.name)
        Menu("Choose a symbol") {
            ForEach(Self.symbols, id: \.self) { name in
                Button { spec.wrappedValue.name = name } label: { Label(name, systemImage: name) }
            }
            ForEach(model.availableFields.filter { $0.kind == .symbol }) { field in
                Button(field.title) { spec.wrappedValue.name = field.value }
            }
        }
        number("Size", spec.size, in: 8...96)
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func bar(_ spec: Binding<BarSpec>) -> some View {
        NumberValuePicker(value: spec.value, fields: numberFields)
        TextField("Full at", value: positive(spec.max), format: .number)
        number("Thickness", spec.height, in: 2...30)
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func gauge(_ spec: Binding<GaugeSpec>) -> some View {
        NumberValuePicker(value: spec.value, fields: numberFields)
        TextField("Full at", value: positive(spec.max), format: .number)
        TextField("Text inside", text: optionalText(spec.label))
        number("Size", Binding(get: { spec.wrappedValue.size }, set: {
            spec.wrappedValue.size = $0
            spec.wrappedValue.lineWidth = min(spec.wrappedValue.lineWidth, $0 / 2)
        }), in: 24...200)
        number("Thickness", spec.lineWidth, in: 1...max(2, spec.wrappedValue.size / 2))
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func chart(_ spec: Binding<SparklineSpec>) -> some View {
        if spec.wrappedValue.value != nil {
            NumberValuePicker(value: Binding(get: { spec.wrappedValue.value ?? "" },
                                             set: { spec.wrappedValue.value = $0 }), fields: numberFields)
        }
        Toggle("Shade under the line", isOn: spec.fill)
        number("Line thickness", spec.lineWidth, in: 0.5...6)
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func field(_ spec: Binding<FieldSpec>) -> some View {
        TextField("Hint", text: spec.placeholder)
        number("Text size", spec.size, in: 8...40)
        Toggle("Rounded background", isOn: Binding(get: { spec.wrappedValue.look == .filled },
                                                   set: { spec.wrappedValue.look = $0 ? .filled : .plain }))
        Text(spec.wrappedValue.url != nil ? "Return opens the address with the text in it."
             : "Return sends the text to \(spec.wrappedValue.script.isEmpty ? "a script of the widget" : spec.wrappedValue.script).")
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func folder(_ spec: Binding<FolderSpec>) -> some View {
        TextField("Folder", text: spec.path)
        Button("Choose Folder…") {
            let panel = NSOpenPanel()
            panel.message = "Choose the folder the widget shows"
            panel.prompt = "Use Folder"
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false
            if panel.runModal() == .OK, let url = panel.url {
                let home = NSHomeDirectory()
                spec.wrappedValue.path = url.path == home ? "~" : url.path.hasPrefix(home + "/") ? "~" + url.path.dropFirst(home.count) : url.path
            }
        }
        Picker("Show", selection: spec.view) {
            Text("A list").tag(FolderView.list)
            Text("Icons").tag(FolderView.grid)
        }
        Picker("Sort by", selection: spec.sort) {
            Text("Newest first").tag(FolderSort.modified)
            Text("Name").tag(FolderSort.name)
            Text("Largest first").tag(FolderSort.size)
            Text("Kind").tag(FolderSort.kind)
        }
        if spec.wrappedValue.view == .list {
            Picker("Next to the name", selection: spec.detail) {
                Text("When it changed").tag(FolderDetail.date)
                Text("Its size").tag(FolderDetail.size)
                Text("Nothing").tag(FolderDetail.none)
            }
        } else {
            Stepper("Columns: \(spec.wrappedValue.columns)", value: spec.columns, in: 1...8)
        }
        Stepper("Items: \(spec.wrappedValue.limit)", value: spec.limit, in: 1...50)
        Toggle("Show hidden files", isOn: spec.showHidden)
        Toggle("Copy in files dropped on it", isOn: Binding(get: { spec.wrappedValue.drop == .copy },
                                                           set: { spec.wrappedValue.drop = $0 ? .copy : .none }))
        Text("Click opens an item. Right-click shows it in the Finder. Files are only ever copied in, never overwritten, moved or removed.")
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func image(_ spec: Binding<ImageSpec>) -> some View {
        let path = spec.wrappedValue.path
        // The name of the value, as for a text, so it is clear where the picture comes from.
        TextField("Picture", text: spec.path, axis: .vertical).lineLimit(1...3)
        if path.contains("{{") {
            Text("This picture comes from the data. Choosing a file replaces that.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Button("Choose File…") { choosePicture() }
        let fields = model.availableFields.filter { $0.kind == .image }
        if !fields.isEmpty {
            Menu("Use a picture from the data") {
                ForEach(fields) { field in
                    Button("\(field.title)  \(field.value)") { spec.wrappedValue.path = field.value }
                }
            }
        }
        Picker("Fit", selection: spec.fit) {
            Text("Show all of it").tag(ImageFit.fit)
            Text("Fill the space").tag(ImageFit.fill)
        }
        number("Rounded corners", spec.radius, in: 0...60)
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.message = "Choose a picture for the widget"
        panel.prompt = "Use Picture"
        panel.allowedContentTypes = [.image, .pdf]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let file = panel.url { model.choosePicture(file) }
    }

    @ViewBuilder private func list(_ spec: Binding<ListSpec>) -> some View {
        if let fields = model.elementData?.listFields, !fields.isEmpty {
            Picker("Entries", selection: spec.items) {
                ForEach(fields) { Text($0.title).tag($0.value) }
                if !fields.contains(where: { $0.value == spec.wrappedValue.items }) {
                    Text(spec.wrappedValue.items).tag(spec.wrappedValue.items)
                }
            }
        }
        Stepper("Show at most \(spec.wrappedValue.limit)", value: spec.limit, in: 1...20)
        Text("Select the element inside to change how each entry looks.").font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func stack(_ spec: Binding<StackSpec>, isRow: Bool) -> some View {
        Picker("Align", selection: spec.alignment) {
            Text(isRow ? "Top" : "Left").tag(isRow ? StackAlignment.top : .leading)
            Text("Center").tag(StackAlignment.center)
            Text(isRow ? "Bottom" : "Right").tag(isRow ? StackAlignment.bottom : .trailing)
        }
        number("Space between", Binding(get: { spec.wrappedValue.spacing ?? 8 },
                                        set: { spec.wrappedValue.spacing = $0 }), in: 0...40)
        Text("Use Add to put elements in this \(isRow ? "row" : "column").").font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func layers(_ spec: Binding<ZStackSpec>) -> some View {
        Picker("Align", selection: spec.alignment) {
            ForEach(ZStackAlignment.allCases, id: \.self) {
                Text($0.rawValue.replacingOccurrences(of: "-", with: " ").capitalized).tag($0)
            }
        }
        Text("Elements are drawn on top of each other, the first one at the back.")
            .font(.caption).foregroundStyle(.secondary)
    }

    // MARK: Space around

    @ViewBuilder private func spacing(_ node: LayoutNode) -> some View {
        Section("Space") {
            number("Padding", Binding(get: { node.style.padding.leading },
                                      set: { style.wrappedValue.style.padding = Insets(all: $0) }), in: 0...40)
            fixedSize("Fixed width", style.style.width, default: 200)
            if [.image, .chart, .layers].contains(ElementType(of: node)) {
                fixedSize("Fixed height", style.style.height, default: 100)
            }
        }
    }

    @ViewBuilder private func fixedSize(_ title: String, _ value: Binding<Double?>, default start: Double) -> some View {
        Toggle(title, isOn: Binding(get: { value.wrappedValue != nil }, set: { value.wrappedValue = $0 ? start : nil }))
        if let current = value.wrappedValue {
            number("Points", Binding(get: { current }, set: { value.wrappedValue = $0 }), in: 10...600)
        }
    }

    // MARK: Helpers

    private var numberFields: [DataField] {
        model.availableFields.filter { $0.kind == .percent } + model.availableFields.filter { $0.kind == .number }
    }

    private func number(_ title: String, _ value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        SliderRow(title, value: value, in: range)
    }

    private func positive(_ value: Binding<Double>) -> Binding<Double> {
        Binding(get: { value.wrappedValue }, set: { if $0 > 0 { value.wrappedValue = $0 } })
    }

    private func optionalText(_ value: Binding<String?>) -> Binding<String> {
        Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0.isEmpty ? nil : $0 })
    }

    private func weightName(_ weight: FontWeight) -> String {
        weight == .ultraLight ? "Ultra light" : weight.rawValue.capitalized
    }

    private static let symbols = [
        "star.fill", "heart.fill", "bolt.fill", "flame.fill", "bell.fill", "house.fill", "clock", "calendar",
        "cloud.fill", "sun.max.fill", "moon.fill", "cpu", "memorychip", "internaldrive", "wifi", "battery.100",
        "music.note", "checkmark.circle", "timer", "photo", "arrow.up", "arrow.down",
    ]
}

/// Picks the number a bar, ring or chart draws.
private struct NumberValuePicker: View {
    @Binding var value: String
    let fields: [DataField]

    var body: some View {
        if fields.isEmpty {
            TextField("Value", text: $value)
        } else {
            Picker("Value", selection: $value) {
                ForEach(fields) { Text($0.title).tag($0.value) }
                // A value written by a template that the list cannot name.
                if !fields.contains(where: { $0.value == value }) { Text(value).tag(value) }
            }
        }
    }
}

/// Picks a color by name, or a custom one.
private struct ColorSetting: View {
    @Binding var color: ColorValue?

    private enum Choice: Hashable { case standard, primary, secondary, accent, custom, data }

    var body: some View {
        Picker("Color", selection: choice) {
            Text("Default").tag(Choice.standard)
            Text("Text").tag(Choice.primary)
            Text("Faded").tag(Choice.secondary)
            Text("Accent").tag(Choice.accent)
            Text("Custom").tag(Choice.custom)
            if case .template = color { Text("Changes with the data").tag(Choice.data) }
        }
        if case .fixed(let fixed) = color, case .rgba = fixed {
            ColorPicker("Custom color", selection: Binding(
                get: { Color(fixed) },
                set: { if let new = FixedColor($0) { color = .fixed(new) } }))
        }
    }

    private var choice: Binding<Choice> {
        Binding(
            get: {
                switch color {
                case nil: return .standard
                case .fixed(.primary): return .primary
                case .fixed(.secondary): return .secondary
                case .fixed(.accent): return .accent
                case .fixed(.rgba): return .custom
                case .template: return .data
                }
            },
            set: { new in
                switch new {
                case .standard: color = nil
                case .primary: color = .fixed(.primary)
                case .secondary: color = .fixed(.secondary)
                case .accent: color = .fixed(.accent)
                case .custom: color = .fixed(.rgba(red: 1, green: 0.6, blue: 0.2, alpha: 1))
                case .data: break
                }
            })
    }
}

/// What a button shows and does.
private struct ButtonSettings: View {
    @Binding var spec: ButtonSpec
    let source: DataSource?

    private enum Choice: Hashable {
        case refresh, website, app, file
        case data(String)
        case other
    }

    var body: some View {
        TextField("Label", text: Binding(get: { spec.label ?? "" }, set: { spec.label = $0.isEmpty ? nil : $0 }))
        TextField("Symbol name", text: Binding(get: { spec.icon ?? "" }, set: { spec.icon = $0.isEmpty ? nil : $0 }))
        TextField("Tooltip", text: Binding(get: { spec.help ?? "" }, set: { spec.help = $0.isEmpty ? nil : $0 }))
        Picker("When clicked", selection: choice) {
            Text("Refresh the data").tag(Choice.refresh)
            Text("Open a website").tag(Choice.website)
            Text("Open an app").tag(Choice.app)
            Text("Open a file or folder").tag(Choice.file)
            ForEach(source?.actions ?? []) { Text($0.title).tag(Choice.data($0.id)) }
            if choice.wrappedValue == .other { Text("Run a script").tag(Choice.other) }
        }
        switch spec.action {
        case .openURL(let url):
            TextField("Address", text: Binding(get: { url }, set: { spec.action = .openURL($0) }))
        case .openApp(let name):
            TextField("App name", text: Binding(get: { name }, set: { spec.action = .openApp($0) }))
        case .openPath(let path):
            TextField("Path", text: Binding(get: { path }, set: { spec.action = .openPath($0) }))
        case .refresh, .runScript:
            EmptyView()
        }
        Toggle("Rounded background", isOn: Binding(get: { spec.look == .filled },
                                                   set: { spec.look = $0 ? .filled : .plain }))
        ColorSetting(color: $spec.color)
    }

    private var choice: Binding<Choice> {
        Binding(
            get: {
                switch spec.action {
                case .refresh: return .refresh
                case .openURL: return .website
                case .openApp: return .app
                case .openPath: return .file
                case .runScript:
                    let match = source?.actions.first { $0.buttonAction == spec.action }
                    return match.map { .data($0.id) } ?? .other
                }
            },
            set: { new in
                // Only a script action can have these, and they belong to the old one.
                if new != .other { spec.optimistic = [:] }
                switch new {
                case .refresh: spec.action = .refresh
                case .website: spec.action = .openURL("https://")
                case .app: spec.action = .openApp("Calendar")
                case .file: spec.action = .openPath("~/Documents")
                case .data(let id):
                    guard let action = source?.actions.first(where: { $0.id == id }) else { return }
                    spec.action = action.buttonAction
                    spec.icon = action.symbol
                    spec.help = action.title
                case .other: break
                }
            })
    }
}
