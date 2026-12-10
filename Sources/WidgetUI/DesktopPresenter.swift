import AppKit
import WidgetCore
import WidgetRuntime

/// Shows a ``WidgetManager``'s widgets as desktop panels.
@MainActor
public final class DesktopPresenter: WidgetManagerDelegate {
    public let windows = DesktopWindowManager()
    /// Called whenever widgets or issues change, for refreshing menus.
    public var onUpdate: ((WidgetManager) -> Void)?
    /// Called when a widget was dragged or resized but its file could not be changed.
    public var onMoveError: ((Error) -> Void)?

    public init() {}

    public func widgetManager(_ manager: WidgetManager, show widget: LoadedWidget) {
        windows.onPlacementWarning = { [weak manager] name, message in
            manager?.setPlacementWarning(message, forWidgetNamed: name)
        }
        windows.onMove = { [weak self, weak manager] name, offset in
            guard let manager else { return false }
            return self?.move(widgetNamed: name, to: offset, in: manager) ?? false
        }
        windows.onResize = { [weak self, weak manager] name, width, height, offset in
            guard let manager else { return false }
            return self?.rewrite(widgetNamed: name, in: manager) { text, file in
                let sized = try SizeRewriter.rewrite(text, width: width, height: height, file: file)
                // Pulling the side the widget is anchored by moves it too.
                let new = Offset(x: offset.x, y: offset.y)
                guard try WidgetParser.parse(yaml: sized, file: file).offset != new else { return sized }
                return try OffsetRewriter.rewrite(sized, offset: new, file: file)
            } ?? false
        }
        windows.show(id: widget.name, definition: widget.definition, store: widget.controller.store,
                     theme: WidgetTheme(global: manager.globalConfig, definition: widget.definition),
                     widgetFile: widget.file,
                     performAction: { [weak controller = widget.controller] in controller?.perform($0) })
    }

    public func widgetManager(_ manager: WidgetManager, hideWidgetNamed name: String) {
        windows.hide(id: name)
    }

    /// Writes the new offset into the widget's file, leaving the rest of it as it is.
    private func move(widgetNamed name: String, to offset: CGPoint, in manager: WidgetManager) -> Bool {
        rewrite(widgetNamed: name, in: manager) { text, file in
            try OffsetRewriter.rewrite(text, offset: Offset(x: offset.x, y: offset.y), file: file)
        }
    }

    private func rewrite(widgetNamed name: String, in manager: WidgetManager,
                         _ change: (_ text: String, _ file: String) throws -> String) -> Bool {
        guard let widget = manager.widgets.first(where: { $0.name == name }) else { return false }
        // Writing to a link would replace it with a plain file.
        let file = widget.file.resolvingSymlinksInPath()
        do {
            let text = try String(contentsOf: file, encoding: .utf8)
            let new = try change(text, file.lastPathComponent)
            try new.write(to: file, atomically: true, encoding: .utf8)
            return true
        } catch {
            onMoveError?(error)
            return false
        }
    }

    public func widgetManagerDidUpdate(_ manager: WidgetManager) {
        onUpdate?(manager)
    }
}
