import Foundation

/// The kinds of element the editor offers, with the names people see.
public enum ElementType: String, CaseIterable, Identifiable, Sendable {
    case text, icon, bar, gauge, chart, shape, button, field, folder, console, image, list, row, column, layers, spacer

    public var id: Self { self }

    public var title: String {
        switch self {
        case .text: return L("Text")
        case .icon: return L("Icon")
        case .bar: return L("Progress bar")
        case .gauge: return L("Ring")
        case .chart: return L("Line chart")
        case .shape: return L("Shape")
        case .button: return L("Button")
        case .field: return L("Text field")
        case .folder: return L("Folder")
        case .console: return L("Console")
        case .image: return L("Picture")
        case .list: return L("List")
        case .row: return L("Row")
        case .column: return L("Column")
        case .layers: return L("Layers")
        case .spacer: return L("Flexible space")
        }
    }

    public var symbol: String {
        switch self {
        case .text: return "textformat"
        case .icon: return "star"
        case .bar: return "minus.rectangle"
        case .gauge: return "gauge.with.needle"
        case .chart: return "chart.xyaxis.line"
        case .shape: return "circle.square"
        case .button: return "button.programmable"
        case .field: return "character.cursor.ibeam"
        case .folder: return "folder"
        case .console: return "terminal"
        case .image: return "photo"
        case .list: return "list.bullet"
        case .row: return "rectangle.split.3x1"
        case .column: return "rectangle.split.1x2"
        case .layers: return "square.stack"
        case .spacer: return "arrow.left.and.right"
        }
    }

    public init(of node: LayoutNode) {
        switch node.kind {
        case .text: self = .text
        case .icon: self = .icon
        case .bar: self = .bar
        case .gauge: self = .gauge
        case .sparkline: self = .chart
        case .shape: self = .shape
        case .button: self = .button
        case .field: self = .field
        case .folder: self = .folder
        case .console: self = .console
        case .image: self = .image
        case .list: self = .list
        case .hstack: self = .row
        case .vstack: self = .column
        case .zstack: self = .layers
        case .spacer: self = .spacer
        }
    }

    /// A list only makes sense when the data has one.
    public func isAvailable(with source: DataSource?) -> Bool {
        switch self {
        case .list: return source?.listFields.isEmpty == false
        // A field needs a script of the widget to hand its text to, which only a template brings.
        case .field: return false
        default: return true
        }
    }

    /// A new element of this kind, already showing something from the data when it can.
    public func make(with source: DataSource?) -> LayoutNode {
        let number = source?.numberFields.first?.value ?? "50"
        switch self {
        case .text:
            return LayoutNode(.text(TextSpec(value: source?.fields.first(where: \.isReadable)?.text ?? L("Text"))))
        case .icon:
            return LayoutNode(.icon(IconSpec(name: source?.symbol ?? "star.fill", size: 24)))
        case .bar:
            return LayoutNode(.bar(BarSpec(value: number)), style: Style(width: 160))
        case .gauge:
            return LayoutNode(.gauge(GaugeSpec(value: number)))
        case .chart:
            return LayoutNode(.sparkline(SparklineSpec(value: number, min: 0, max: 100, fill: true)))
        case .shape:
            return LayoutNode(.shape(ShapeSpec(shape: .circle, fill: .fixed(.accent))), style: Style(width: 40, height: 40))
        case .button:
            return LayoutNode(.button(ButtonSpec(icon: "arrow.clockwise", help: L("Refresh"), action: .refresh)))
        case .console:
            return LayoutNode(.console(ConsoleSpec()), style: Style(width: 360))
        case .field:
            return LayoutNode(.field(FieldSpec(script: "")))
        case .folder:
            return LayoutNode(.folder(FolderSpec(path: "~/Downloads")), style: Style(width: 260))
        case .image:
            return LayoutNode(.image(ImageSpec(path: source?.imageFields.first?.value ?? "", fit: .fill, radius: 10)),
                              style: Style(width: 200, height: 130))
        case .list:
            let field = source?.listFields.first
            var item = TextSpec(value: "{{ item }}")
            if case .list(let itemFields)? = field?.kind, let first = itemFields.first { item.value = first.text }
            return LayoutNode(.list(ListSpec(items: field?.value ?? "{{ items }}", limit: 5, spacing: 4,
                                             item: LayoutNode(.text(item)))))
        case .row:
            return LayoutNode(.hstack(StackSpec(spacing: 8, children: [])))
        case .column:
            return LayoutNode(.vstack(StackSpec(spacing: 4, alignment: .leading, children: [])))
        case .layers:
            return LayoutNode(.zstack(ZStackSpec(children: [])))
        case .spacer:
            return LayoutNode(.spacer(minLength: nil))
        }
    }
}

extension DataField {
    /// Worth showing as words: not an icon name, a picture, a list or a yes/no.
    public var isReadable: Bool {
        switch kind {
        case .text, .number, .percent: return true
        case .flag, .symbol, .image, .list: return false
        }
    }
}

extension DataSource {
    /// Values a bar, ring or chart can draw. Percentages come first.
    public var numberFields: [DataField] {
        fields.filter { $0.kind == .percent } + fields.filter { $0.kind == .number }
    }

    public var imageFields: [DataField] { fields.filter { $0.kind == .image } }

    public var listFields: [DataField] {
        fields.filter { if case .list = $0.kind { return true } else { return false } }
    }

    /// Whether running it can reach the internet or make macOS ask for a permission.
    public var needsConsentToPreview: Bool { usesNetwork || ["now-playing", "next-event"].contains(id) }

    /// The `source` section of a widget that uses this data.
    public var sourceSpec: SourceSpec {
        SourceSpec(script: "./scripts/\(script)", interval: interval, timeout: timeout, on: events)
    }
}
