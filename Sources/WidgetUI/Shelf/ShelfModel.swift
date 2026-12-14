import SwiftUI
import WidgetCore
import WidgetRuntime

/// One widget as the shelf shows it: one of the user's, or a ready-made one still to be added.
struct ShelfItem: Identifiable {
    var id: String { template.map { "template:\($0.id)" } ?? name }
    let name: String
    let isOnDesktop: Bool
    let definition: WidgetDefinition
    let theme: WidgetTheme
    let file: URL
    /// The data its preview is drawn with. It stays empty for a widget whose script has not run.
    let store: WidgetStateStore
    let hasProblem: Bool
    /// Set for a ready-made widget: adding it creates a new widget file.
    var template: WidgetTemplate?

    var title: String { template?.title ?? name }

    /// Its script has given nothing yet, so drawn it would be mostly holes.
    @MainActor var lacksData: Bool {
        // Drawing a ready-made folder would read the Desktop or Downloads, which makes macOS ask for permission.
        if template != nil, !definition.layout.folders.isEmpty { return true }
        return definition.source != nil && store.data == .object([:])
    }
}

/// What the shelf at the bottom of the screen shows, and what the user does with it.
@MainActor
final class ShelfModel: ObservableObject {
    enum Filter: String, CaseIterable {
        /// `onDesktop` and `unused` are the two halves of `all`, the user's widgets.
        case all, onDesktop, unused, ready

        var isPartOfMine: Bool { self == .onDesktop || self == .unused }

        var title: String {
            switch self {
            case .all: return L("My Widgets")
            case .onDesktop: return L("On Desktop")
            case .unused: return L("Not Used")
            case .ready: return L("Ready-Made")
            }
        }
    }

    @Published var items: [ShelfItem] = []
    /// The ready-made widgets, listed under their own filter.
    @Published var templates: [ShelfItem] = []
    @Published var search = ""
    @Published var filter = Filter.all
    /// A widget is being held over the shelf: letting go takes it off the desktop.
    @Published var isDropTarget = false

    var onToggle: (ShelfItem) -> Void = { _ in }
    var onDrag: (ShelfItem) -> Void = { _ in }
    var onEdit: (String) -> Void = { _ in }
    var onDelete: (String) -> Void = { _ in }
    var onExport: (String) -> Void = { _ in }
    var onNew: () -> Void = {}
    var onDone: () -> Void = {}

    var shown: [ShelfItem] {
        let list = filter == .ready ? templates : items.filter { matches($0, filter) }
        return list.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }
    }

    func count(_ filter: Filter) -> Int {
        filter == .ready ? templates.count : items.filter { matches($0, filter) }.count
    }

    private func matches(_ item: ShelfItem, _ filter: Filter) -> Bool {
        switch filter {
        case .all: return true
        case .onDesktop: return item.isOnDesktop
        case .unused: return !item.isOnDesktop
        case .ready: return false
        }
    }
}
