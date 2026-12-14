import Foundation
import WidgetCore
import WidgetRuntime

/// One package the user is deciding about, and then has installed.
@MainActor
final class InstallModel: ObservableObject {
    let package: WidgetPackage
    let review: PackageReview
    private let manager: WidgetManager
    @Published private(set) var plan: PackageInstallPlan
    /// The name it was installed under.
    @Published private(set) var installed: String?
    @Published private(set) var isOn = false
    @Published private(set) var errorMessage: String?

    init(package: WidgetPackage, manager: WidgetManager) throws {
        self.package = package
        self.manager = manager
        review = package.review
        plan = try Self.plan(package, manager)
    }

    private static func plan(_ package: WidgetPackage, _ manager: WidgetManager) throws -> PackageInstallPlan {
        let reserved = manager.widgets.flatMap { widget in
            widget.definition.scriptPaths.map { path in
                var path = path
                while path.hasPrefix("./") { path.removeFirst(2) }
                return path
            }
        }
        return try package.installPlan(in: manager.widgetsDirectory, taken: Set(manager.widgets.map(\.name)),
                                       reserved: Set(reserved))
    }

    /// Writes the widget, off: none of its scripts runs until the user adds it to the desktop.
    func install() {
        do {
            // The folder may have changed while the window was open.
            let current = try Self.plan(package, manager)
            guard current == plan else {
                plan = current
                errorMessage = L("Your widgets changed meanwhile. Check the details and install again.")
                return
            }
            // Before the file exists, so it is never loaded as running.
            manager.setEnabled(false, widgetNamed: current.name)
            try WidgetPackage.install(current, in: manager.widgetsDirectory)
            manager.reload()
            errorMessage = nil
            installed = current.name
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func addToDesktop() {
        guard let installed else { return }
        manager.setEnabled(true, widgetNamed: installed)
        isOn = true
    }
}
