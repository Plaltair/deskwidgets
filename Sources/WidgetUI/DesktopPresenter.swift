import AppKit
import WidgetCore
import WidgetRuntime

/// Shows a ``WidgetManager``'s widgets as desktop panels.
@MainActor
public final class DesktopPresenter: WidgetManagerDelegate {
    public let windows = DesktopWindowManager()
    /// Called whenever widgets or issues change, for refreshing menus.
    public var onUpdate: ((WidgetManager) -> Void)?

    public init() {}

    public func widgetManager(_ manager: WidgetManager, show widget: LoadedWidget) {
        windows.onPlacementWarning = { [weak manager] name, message in
            manager?.setPlacementWarning(message, forWidgetNamed: name)
        }
        windows.show(id: widget.name, definition: widget.definition, store: widget.controller.store,
                     theme: WidgetTheme(global: manager.globalConfig, definition: widget.definition),
                     widgetFile: widget.file,
                     performAction: { [weak controller = widget.controller] in controller?.perform($0) })
    }

    public func widgetManager(_ manager: WidgetManager, hideWidgetNamed name: String) {
        windows.hide(id: name)
    }

    public func widgetManagerDidUpdate(_ manager: WidgetManager) {
        onUpdate?(manager)
    }
}
