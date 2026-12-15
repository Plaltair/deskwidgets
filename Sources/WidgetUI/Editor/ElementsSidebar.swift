import AppKit
import SwiftUI
import WidgetCore

/// The widget as the root of an indented list of its elements, with buttons to add, move, copy and remove them.
/// The root row is "nothing selected": the settings of the whole widget show on the right.
struct ElementsSidebar: View {
    @ObservedObject var model: WidgetEditorModel
    /// Elements whose children are hidden in the list.
    @State private var collapsed: Set<LayoutPath> = []
    @StateObject private var press = PressWatcher()

    /// The tag of the root row. No element has a path like it.
    private static let widgetRow: LayoutPath = [-1]

    private struct Row: Identifiable {
        let id: LayoutPath
        let node: LayoutNode
    }

    var body: some View {
        let rows = model.base.layout.outline
            .filter { entry in !collapsed.contains { $0.count < entry.path.count && entry.path.starts(with: $0) } }
            .map { Row(id: $0.path, node: $0.node) }
        let selection = Binding<LayoutPath?>(get: { model.isDeselected ? Self.widgetRow : model.selection }, set: { new in
            // The list sets this while it is being updated, when nothing may change yet.
            DispatchQueue.main.async {
                guard let new else { return }
                if new == Self.widgetRow {
                    if !model.isDeselected { model.deselect() }
                } else if new != model.selection || model.isDeselected {
                    model.selection = new
                }
            }
        })
        VStack(spacing: 0) {
            List(selection: selection) {
                HStack(spacing: 8) {
                    Image(systemName: "macwindow").frame(width: 18).modifier(SidebarIconColor()).accessibilityHidden(true)
                    Text(L("Widget")).fontWeight(.medium)
                    Text(model.customization.name).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .tag(Self.widgetRow)
                .accessibilityElement(children: .combine)
                ForEach(rows) { row in
                    let type = ElementType(of: row.node)
                    HStack(spacing: 8) {
                        disclosure(row)
                        Image(systemName: type.symbol).frame(width: 18).modifier(SidebarIconColor()).accessibilityHidden(true)
                        Text(type.title)
                        Text(detail(row.node)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    // One step in from the widget they belong to.
                    .padding(.leading, CGFloat(row.id.count + 1) * 14)
                    // The whole row answers a click, also its empty part on the right.
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .tag(row.id)
                    .accessibilityElement(children: .combine)
                    // Clicking the selected row again goes back to the widget.
                    .simultaneousGesture(TapGesture().onEnded {
                        if press.wasSelected == row.id { model.deselect() }
                    })
                }
            }
            .listStyle(.sidebar)
            .onAppear { press.start { model.isDeselected ? nil : model.selection } }
            .onDisappear { press.stop() }
            // A selection that appears inside a hidden branch (a new element, undo) opens the way to it.
            .onChange(of: model.selection) { _, new in
                collapsed = collapsed.filter { !($0.count < new.count && new.starts(with: $0)) }
            }
            Divider()
            toolbar
        }
    }

    /// The arrow that shows or hides what is inside an element; the others keep its room so rows line up.
    @ViewBuilder private func disclosure(_ row: Row) -> some View {
        if row.node.children.isEmpty {
            Color.clear.frame(width: 12, height: 12)
        } else {
            let isOpen = !collapsed.contains(row.id)
            Button {
                if isOpen {
                    collapsed.insert(row.id)
                    // What is selected inside would vanish from the list: the container takes over.
                    if model.selection.count > row.id.count, model.selection.starts(with: row.id) {
                        model.selection = row.id
                    }
                } else {
                    collapsed.remove(row.id)
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: 12, height: 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isOpen ? L("Hide what is inside") : L("Show what is inside"))
            .accessibilityLabel(isOpen ? L("Hide what is inside") : L("Show what is inside"))
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(ElementType.allCases.filter { $0.isAvailable(with: model.elementData) }) { type in
                    Button { model.add(type) } label: { Label(type.title, systemImage: type.symbol) }
                }
            } label: {
                Label(L("Add"), systemImage: "plus")
            }
            .fixedSize()
            Spacer()
            icon("arrow.up", L("Move up"), enabled: model.base.layout.canMove(at: model.selection, by: -1)) {
                model.moveSelected(by: -1)
            }
            icon("arrow.down", L("Move down"), enabled: model.base.layout.canMove(at: model.selection, by: 1)) {
                model.moveSelected(by: 1)
            }
            icon("plus.square.on.square", L("Duplicate"), enabled: model.base.layout.canRemove(at: model.selection)) {
                model.duplicateSelected()
            }
            icon("trash", L("Delete"), enabled: model.base.layout.canRemove(at: model.selection)) {
                model.removeSelected()
            }
        }
        .padding(8)
    }

    private func icon(_ symbol: String, _ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .disabled(!enabled)
            .help(title)
            .accessibilityLabel(title)
    }

    /// A few words that tell this element apart from others of its kind.
    private func detail(_ node: LayoutNode) -> String {
        switch node.kind {
        case .text(let s): return describe(s.value)
        case .icon(let s): return describe(s.name)
        case .bar(let s): return describe(s.value)
        case .gauge(let s): return describe(s.value)
        case .sparkline(let s): return describe(s.value ?? s.values ?? "")
        case .shape(let s): return s.shape.rawValue
        case .button(let s): return s.label.map(describe) ?? s.help ?? ""
        case .field(let s): return s.placeholder
        case .folder(let s): return s.path
        case .console(let s): return s.path
        default: return ""
        }
    }

    /// Shows the name of a value ("CPU use") instead of its template.
    private func describe(_ text: String) -> String {
        let fields = model.elementData?.fields ?? []
        return fields.first { $0.text == text || $0.value == text }?.title ?? text
    }
}

/// The accent color, except on a selected row: there the highlight has that color, so the icon turns
/// white like the text next to it.
struct SidebarIconColor: ViewModifier {
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View {
        content.foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
    }
}

/// Notes what was selected when the mouse went down. The list changes the selection on that press, so by
/// the time the click ends it cannot tell a click on the selected row from the click that selected it.
@MainActor
private final class PressWatcher: ObservableObject {
    private(set) var wasSelected: LayoutPath?
    private var monitor: Any?

    func start(selection: @escaping @MainActor () -> LayoutPath?) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated { self?.wasSelected = selection() }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
