import SwiftUI
import UniformTypeIdentifiers
import WidgetCore

/// The settings of the selected element.
struct ElementInspector: View {
    @ObservedObject var model: WidgetEditorModel

    var body: some View {
        if model.isDeselected {
            Text(L("Select an element to change it."))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
        } else {
            form
        }
    }

    private var form: some View {
        let node = model.selectedNode
        return Form {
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
        case .shape(let s): shape(bind(s) { .shape($0) })
        case .button(let s): ButtonSettings(spec: bind(s) { .button($0) }, source: model.elementData)
        case .field(let s): field(bind(s) { .field($0) })
        case .folder(let s): folder(bind(s) { .folder($0) })
        case .console(let s): console(bind(s) { .console($0) })
        case .image(let s): image(bind(s) { .image($0) })
        case .list(let s): list(bind(s) { .list($0) })
        case .vstack(let s): stack(bind(s) { .vstack($0) }, isRow: false)
        case .hstack(let s): stack(bind(s) { .hstack($0) }, isRow: true)
        case .zstack(let s): layers(bind(s) { .zstack($0) })
        case .spacer:
            Text(L("Takes up the free space, pushing its neighbors apart.")).foregroundStyle(.secondary)
        }
    }

    // MARK: Elements

    @ViewBuilder private func text(_ spec: Binding<TextSpec>) -> some View {
        TextField(L("Text"), text: spec.value, axis: .vertical).lineLimit(1...4)
        let readable = model.availableFields.filter(\.isReadable)
        Menu(L("Insert a value")) {
            // The value takes the place of the text, so choosing twice does not repeat it.
            let insert = { (text: String) in spec.wrappedValue.value = text }
            ForEach(readable) { field in
                Button(field.title) { insert(field.text) }
            }
            if !readable.isEmpty { Divider() }
            Section(L("From DeskWidgets, no script needed")) {
                ForEach(MacVariable.allCases.filter(\.isCheap)) { variable in
                    Menu(variable.title) {
                        ForEach(variable.examples.filter(\.forText)) { example in
                            Button(example.title) { insert(example.template) }
                        }
                    }
                }
            }
            Divider()
            Button(L("All variables…")) { VariablesWindowController.shared.show() }
        }
        number(L("Text size"), spec.font.size, in: 8...96)
        Picker(L("Weight"), selection: spec.font.weight) {
            ForEach(FontWeight.allCases, id: \.self) { Text(weightName($0)).tag($0) }
        }
        Picker(L("Style"), selection: spec.font.design) {
            Text(L("Normal")).tag(FontDesign?.none)
            Text(L("Rounded")).tag(FontDesign?.some(.rounded))
            Text(L("Monospaced")).tag(FontDesign?.some(.monospaced))
            Text(L("Serif")).tag(FontDesign?.some(.serif))
        }
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func icon(_ spec: Binding<IconSpec>) -> some View {
        TextField(L("Symbol name"), text: spec.name)
        Menu(L("Choose a symbol")) {
            ForEach(Self.symbols, id: \.self) { name in
                Button { spec.wrappedValue.name = name } label: { Label(name, systemImage: name) }
            }
            ForEach(model.availableFields.filter { $0.kind == .symbol }) { field in
                Button(field.title) { spec.wrappedValue.name = field.value }
            }
        }
        number(L("Size"), spec.size, in: 8...96)
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func bar(_ spec: Binding<BarSpec>) -> some View {
        NumberValuePicker(value: spec.value, fields: numberFields)
        TextField(L("Full at"), value: positive(spec.max), format: .number)
        number(L("Thickness"), spec.height, in: 2...30)
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func gauge(_ spec: Binding<GaugeSpec>) -> some View {
        NumberValuePicker(value: spec.value, fields: numberFields)
        TextField(L("Full at"), value: positive(spec.max), format: .number)
        TextField(L("Text inside"), text: optionalText(spec.label))
        number(L("Size"), Binding(get: { spec.wrappedValue.size }, set: {
            spec.wrappedValue.size = $0
            spec.wrappedValue.lineWidth = min(spec.wrappedValue.lineWidth, $0 / 2)
        }), in: 24...200)
        number(L("Thickness"), spec.lineWidth, in: 1...max(2, spec.wrappedValue.size / 2))
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func chart(_ spec: Binding<SparklineSpec>) -> some View {
        if spec.wrappedValue.value != nil {
            NumberValuePicker(value: Binding(get: { spec.wrappedValue.value ?? "" },
                                             set: { spec.wrappedValue.value = $0 }), fields: numberFields)
        }
        Toggle(L("Shade under the line"), isOn: spec.fill)
        number(L("Line thickness"), spec.lineWidth, in: 0.5...6)
        ColorSetting(color: spec.color)
    }

    @ViewBuilder private func shape(_ spec: Binding<ShapeSpec>) -> some View {
        Picker(L("Shape"), selection: spec.shape) {
            Text(L("Rectangle")).tag(ShapeKind.rect)
            Text(L("Circle")).tag(ShapeKind.circle)
            Text(L("Capsule")).tag(ShapeKind.capsule)
        }
        if spec.wrappedValue.shape == .rect { number(L("Corner radius"), spec.radius, in: 0...60) }
        ColorSetting(title: L("Fill"), color: spec.fill)
        ColorSetting(title: L("Outline"), color: spec.stroke)
        if spec.wrappedValue.stroke != nil { number(L("Outline thickness"), spec.lineWidth, in: 0.5...10) }
    }

    @ViewBuilder private func field(_ spec: Binding<FieldSpec>) -> some View {
        TextField(L("Hint"), text: spec.placeholder)
        number(L("Text size"), spec.size, in: 8...40)
        Toggle(L("Rounded background"), isOn: Binding(get: { spec.wrappedValue.look == .filled },
                                                   set: { spec.wrappedValue.look = $0 ? .filled : .plain }))
        Text(spec.wrappedValue.url != nil ? L("Return opens the address with the text in it.")
             : spec.wrappedValue.script.isEmpty ? L("Return sends the text to a script of the widget.")
             : L("Return sends the text to %@.", spec.wrappedValue.script))
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func console(_ spec: Binding<ConsoleSpec>) -> some View {
        TextField(L("Starts in"), text: spec.path)
        Stepper(L("Lines: %lld", spec.wrappedValue.rows), value: spec.rows, in: 3...60)
        number(L("Text size"), spec.size, in: 8...24)
        Text(L("What you type runs in a shell with your permissions. The widget cannot fill in or start a command."))
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func folder(_ spec: Binding<FolderSpec>) -> some View {
        TextField(L("Folder"), text: spec.path)
        Button(L("Choose Folder…")) {
            let panel = NSOpenPanel()
            panel.message = L("Choose the folder the widget shows")
            panel.prompt = L("Use Folder")
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false
            if panel.runModal() == .OK, let url = panel.url {
                let home = NSHomeDirectory()
                spec.wrappedValue.path = url.path == home ? "~" : url.path.hasPrefix(home + "/") ? "~" + url.path.dropFirst(home.count) : url.path
            }
        }
        Picker(L("Show"), selection: spec.view) {
            Text(L("A list")).tag(FolderView.list)
            Text(L("Icons")).tag(FolderView.grid)
        }
        Picker(L("Sort by"), selection: spec.sort) {
            Text(L("Newest first")).tag(FolderSort.modified)
            Text(L("Name")).tag(FolderSort.name)
            Text(L("Largest first")).tag(FolderSort.size)
            Text(L("Kind")).tag(FolderSort.kind)
        }
        if spec.wrappedValue.view == .list {
            Picker(L("Next to the name"), selection: spec.detail) {
                Text(L("When it changed")).tag(FolderDetail.date)
                Text(L("Its size")).tag(FolderDetail.size)
                Text(L("Nothing")).tag(FolderDetail.none)
            }
        } else {
            Stepper(L("Columns: %lld", spec.wrappedValue.columns), value: spec.columns, in: 1...8)
        }
        Stepper(L("Items: %lld", spec.wrappedValue.limit), value: spec.limit, in: 1...50)
        Toggle(L("Show hidden files"), isOn: spec.showHidden)
        Toggle(L("Copy in files dropped on it"), isOn: Binding(get: { spec.wrappedValue.drop == .copy },
                                                           set: { spec.wrappedValue.drop = $0 ? .copy : .none }))
        Text(L("Click opens an item. Right-click shows it in the Finder. Files are only ever copied in, never overwritten, moved or removed."))
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func image(_ spec: Binding<ImageSpec>) -> some View {
        let path = spec.wrappedValue.path
        // The name of the value, as for a text, so it is clear where the picture comes from.
        TextField(L("Picture"), text: spec.path, axis: .vertical).lineLimit(1...3)
        if path.contains("{{") {
            Text(L("This picture comes from the data. Choosing a file replaces that."))
                .font(.caption).foregroundStyle(.secondary)
        }
        Button(L("Choose File…")) { choosePicture() }
        let fields = model.availableFields.filter { $0.kind == .image }
        if !fields.isEmpty {
            Menu(L("Use a picture from the data")) {
                ForEach(fields) { field in
                    Button { spec.wrappedValue.path = field.value } label: { Text(verbatim: "\(field.title)  \(field.value)") }
                }
            }
        }
        Picker(L("Fit"), selection: spec.fit) {
            Text(L("Show all of it")).tag(ImageFit.fit)
            Text(L("Fill the space")).tag(ImageFit.fill)
        }
        number(L("Rounded corners"), spec.radius, in: 0...60)
        if let count = frameCount(ofPicture: path) {
            Picker(L("Moves"), selection: spec.play) {
                Text(L("Never")).tag(ImagePlay.none)
                Text(L("While the pointer is over it")).tag(ImagePlay.hover)
                Text(L("Between two clicks")).tag(ImagePlay.click)
            }
            let frame = Binding(get: { min(spec.wrappedValue.frame, count) }, set: { spec.wrappedValue.frame = $0 })
            Stepper(L("Still frame: %lld of %lld", frame.wrappedValue, count), value: frame, in: 1...count)
            Text(L("It shows this frame when it is not moving."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// How many frames the picture has, `nil` when it is not an animated one (or not found yet).
    private func frameCount(ofPicture path: String) -> Int? {
        let url = model.pictures.waiting[path]
            ?? model.preview.flatMap { ScriptPath.resolve(path, widgetFile: $0.file) }
        return url.flatMap { ImageCache.animation(at: $0)?.count }
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.message = L("Choose a picture for the widget")
        panel.prompt = L("Use Picture")
        panel.allowedContentTypes = [.image, .pdf]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let file = panel.url { model.choosePicture(file) }
    }

    @ViewBuilder private func list(_ spec: Binding<ListSpec>) -> some View {
        if let range = spec.wrappedValue.range {
            Stepper(L("Repeat %lld times", range), value: Binding(get: { range }, set: { spec.wrappedValue.range = $0 }),
                    in: 1...ListSpec.maxRange)
        } else if let fields = model.elementData?.listFields, !fields.isEmpty {
            Picker(L("Entries"), selection: spec.items) {
                ForEach(fields) { Text($0.title).tag($0.value) }
                if !fields.contains(where: { $0.value == spec.wrappedValue.items }) {
                    Text(spec.wrappedValue.items).tag(spec.wrappedValue.items)
                }
            }
        }
        if spec.wrappedValue.range == nil {
            Stepper(L("Show at most %lld", spec.wrappedValue.limit), value: spec.limit, in: 1...20)
        }
        Text(L("Select the element inside to change how each entry looks.")).font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func stack(_ spec: Binding<StackSpec>, isRow: Bool) -> some View {
        Picker(L("Align"), selection: spec.alignment) {
            Text(isRow ? L("Top") : L("Left")).tag(isRow ? StackAlignment.top : .leading)
            Text(L("Center")).tag(StackAlignment.center)
            Text(isRow ? L("Bottom") : L("Right")).tag(isRow ? StackAlignment.bottom : .trailing)
        }
        number(L("Space between"), Binding(get: { spec.wrappedValue.spacing ?? 8 },
                                        set: { spec.wrappedValue.spacing = $0 }), in: 0...40)
        Text(isRow ? L("Use Add to put elements in this row.") : L("Use Add to put elements in this column.")).font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func layers(_ spec: Binding<ZStackSpec>) -> some View {
        Picker(L("Align"), selection: spec.alignment) {
            ForEach(ZStackAlignment.allCases, id: \.self) {
                Text($0.rawValue.replacingOccurrences(of: "-", with: " ").capitalized).tag($0)
            }
        }
        Text(L("Elements are drawn on top of each other, the first one at the back."))
            .font(.caption).foregroundStyle(.secondary)
    }

    // MARK: Space around

    @ViewBuilder private func spacing(_ node: LayoutNode) -> some View {
        Section(L("Space")) {
            number(L("Padding"), Binding(get: { node.style.padding.leading },
                                      set: { style.wrappedValue.style.padding = Insets(all: $0) }), in: 0...40)
            fixedSize(L("Fixed width"), style.style.width, default: 200)
            if [.image, .chart, .layers].contains(ElementType(of: node)) {
                fixedSize(L("Fixed height"), style.style.height, default: 100)
            }
        }
    }

    @ViewBuilder private func fixedSize(_ title: String, _ value: Binding<Double?>, default start: Double) -> some View {
        Toggle(title, isOn: Binding(get: { value.wrappedValue != nil }, set: { value.wrappedValue = $0 ? start : nil }))
        if let current = value.wrappedValue {
            number(L("Points"), Binding(get: { current }, set: { value.wrappedValue = $0 }), in: 10...600)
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
        switch weight {
        case .ultraLight: return L("Ultra light")
        case .thin: return L("Thin")
        case .light: return L("Light")
        case .regular: return L("Regular")
        case .medium: return L("Medium")
        case .semibold: return L("Semibold")
        case .bold: return L("Bold")
        case .heavy: return L("Heavy")
        case .black: return L("Black")
        }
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
            TextField(L("Value"), text: $value)
        } else {
            Picker(L("Value"), selection: $value) {
                ForEach(fields) { Text($0.title).tag($0.value) }
                // A value written by a template that the list cannot name.
                if !fields.contains(where: { $0.value == value }) { Text(value).tag(value) }
            }
        }
    }
}

/// Picks a color by name, or a custom one.
private struct ColorSetting: View {
    var title = L("Color")
    @Binding var color: ColorValue?

    private enum Choice: Hashable { case standard, primary, secondary, accent, custom, data }

    var body: some View {
        Picker(title, selection: choice) {
            Text(L("Default")).tag(Choice.standard)
            Text(L("Text")).tag(Choice.primary)
            Text(L("Faded")).tag(Choice.secondary)
            Text(L("Accent")).tag(Choice.accent)
            Text(L("Custom")).tag(Choice.custom)
            if case .template = color { Text(L("Changes with the data")).tag(Choice.data) }
        }
        if case .fixed(let fixed) = color, case .rgba = fixed {
            ColorPicker(L("Custom color"), selection: Binding(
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
        TextField(L("Label"), text: Binding(get: { spec.label ?? "" }, set: { spec.label = $0.isEmpty ? nil : $0 }))
        TextField(L("Symbol name"), text: Binding(get: { spec.icon ?? "" }, set: { spec.icon = $0.isEmpty ? nil : $0 }))
        TextField(L("Tooltip"), text: Binding(get: { spec.help ?? "" }, set: { spec.help = $0.isEmpty ? nil : $0 }))
        Picker(L("When clicked"), selection: choice) {
            Text(L("Refresh the data")).tag(Choice.refresh)
            Text(L("Open a website")).tag(Choice.website)
            Text(L("Open an app")).tag(Choice.app)
            Text(L("Open a file or folder")).tag(Choice.file)
            ForEach(source?.actions ?? []) { Text($0.title).tag(Choice.data($0.id)) }
            if choice.wrappedValue == .other { Text(L("Run a script")).tag(Choice.other) }
        }
        switch spec.action {
        case .openURL(let url):
            TextField(L("Address"), text: Binding(get: { url }, set: { spec.action = .openURL($0) }))
        case .openApp(let name):
            TextField(L("App name"), text: Binding(get: { name }, set: { spec.action = .openApp($0) }))
        case .openPath(let path):
            TextField(L("Path"), text: Binding(get: { path }, set: { spec.action = .openPath($0) }))
        case .refresh, .runScript:
            EmptyView()
        }
        Toggle(L("Rounded background"), isOn: Binding(get: { spec.look == .filled },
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
