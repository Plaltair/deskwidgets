import SwiftUI
import WidgetCore
import WidgetRuntime

/// One widget as the shelf shows it.
struct ShelfItem: Identifiable {
    var id: String { name }
    let name: String
    let isOnDesktop: Bool
    let definition: WidgetDefinition
    let theme: WidgetTheme
    let file: URL
    /// The data its preview is drawn with. It stays empty for a widget whose script has not run.
    let store: WidgetStateStore
    let hasProblem: Bool

    /// Its script has given nothing yet, so drawn it would be mostly holes.
    @MainActor var lacksData: Bool { definition.source != nil && store.data == .object([:]) }
}

/// What the shelf at the bottom of the screen shows, and what the user does with it.
@MainActor
final class ShelfModel: ObservableObject {
    enum Filter: String, CaseIterable {
        case all, onDesktop, unused

        var title: String {
            switch self {
            case .all: return L("All Widgets")
            case .onDesktop: return L("On Desktop")
            case .unused: return L("Not Used")
            }
        }
    }

    @Published var items: [ShelfItem] = []
    @Published var search = ""
    @Published var filter = Filter.all
    /// A widget is being held over the shelf: letting go takes it off the desktop.
    @Published var isDropTarget = false

    var onToggle: (ShelfItem) -> Void = { _ in }
    var onDrag: (String) -> Void = { _ in }
    var onEdit: (String) -> Void = { _ in }
    var onDelete: (String) -> Void = { _ in }
    var onNew: () -> Void = {}
    var onDone: () -> Void = {}

    var shown: [ShelfItem] {
        items.filter { item in
            matches(item, filter) && (search.isEmpty || item.name.localizedCaseInsensitiveContains(search))
        }
    }

    func count(_ filter: Filter) -> Int { items.filter { matches($0, filter) }.count }

    private func matches(_ item: ShelfItem, _ filter: Filter) -> Bool {
        switch filter {
        case .all: return true
        case .onDesktop: return item.isOnDesktop
        case .unused: return !item.isOnDesktop
        }
    }
}
