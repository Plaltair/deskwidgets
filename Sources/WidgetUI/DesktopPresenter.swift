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

    /// Widgets that are off, running only to draw their preview in the shelf.
    private var previews: [String: (definition: WidgetDefinition, controller: WidgetController, folder: URL)] = [:]

    /// The ready-made widgets as the shelf draws them, installed in a temporary folder.
    private var templates: (folder: URL, items: [(item: ShelfItem, controller: WidgetController?)])?

    public init() {}

    public func widgetManager(_ manager: WidgetManager, show widget: LoadedWidget) {
        windows.onPlacementWarning = { [weak manager] name, message in
            manager?.setPlacementWarning(message, forWidgetNamed: name)
        }
        windows.onMove = { [weak self, weak manager] name, anchor, offset in
            guard let manager else { return false }
            return self?.move(widgetNamed: name, to: anchor, offset: offset, in: manager) ?? false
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

    /// Writes the new position and offset into the widget's file, leaving the rest of it as it is.
    private func move(widgetNamed name: String, to anchor: WidgetAnchor, offset: CGPoint,
                      in manager: WidgetManager) -> Bool {
        rewrite(widgetNamed: name, in: manager) { text, file in
            try OffsetRewriter.rewrite(text, position: anchor, offset: Offset(x: offset.x, y: offset.y), file: file)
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
        windows.onAdd = { [weak manager] name in manager?.setEnabled(true, widgetNamed: name) }
        windows.onAddTemplate = { [weak self, weak manager] template in
            guard let manager else { return nil }
            return self?.add(template, to: manager)
        }
        windows.onDiscard = { [weak self, weak manager] name in
            do {
                // Written a moment ago and not touched since: nothing to keep in the Trash.
                try manager?.delete(widgetNamed: name) { try FileManager.default.removeItem(at: $0) }
            } catch {
                self?.onMoveError?(error)
            }
        }
        windows.onArrangingChange = { [weak self, weak manager] isArranging in
            guard let self, let manager else { return }
            if isArranging { self.fillShelf(from: manager) } else { self.stopPreviews() }
        }
        if windows.isArranging { fillShelf(from: manager) }
        onUpdate?(manager)
    }

    // MARK: Shelf

    private func fillShelf(from manager: WidgetManager) {
        let widgets = manager.widgets
        let broken = Set(manager.issues.filter { $0.kind == .script }.map(\.file))
        let wanted = widgets.filter {
            !$0.isEnabled && DataCatalog.canPreviewWithoutAsking($0.definition, widgetFile: $0.file)
        }
        for (name, preview) in previews where !wanted.contains(where: { $0.name == name && $0.definition == preview.definition }) {
            stopPreview(name)
        }
        var started = 0
        for widget in wanted where previews[widget.name] == nil {
            // What the script keeps between runs goes here, not among the user's files.
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("DeskWidgets-preview-\(UUID().uuidString)", isDirectory: true)
            let controller = WidgetController(definition: widget.definition, widgetFile: widget.file,
                                              configDirectory: folder, settings: RuntimeSettings(manager.globalConfig))
            previews[widget.name] = (widget.definition, controller, folder)
            // Once, not on a timer: the shelf is for choosing, and a script that keeps running for a widget
            // nobody sees costs more than a picture that is a few seconds old. A little apart, so opening
            // the shelf does not start every script at once.
            let name = widget.name
            let delay = Double(started) * 0.15
            started += 1
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                if let current = self?.previews[name]?.controller, current === controller { controller.refresh() }
            }
        }
        windows.shelfModel.items = widgets.map { widget in
            ShelfItem(name: widget.name, isOnDesktop: widget.isEnabled, definition: widget.definition,
                      theme: WidgetTheme(global: manager.globalConfig, definition: widget.definition),
                      file: widget.file,
                      store: previews[widget.name]?.controller.store ?? widget.controller.store,
                      hasProblem: broken.contains(widget.file))
        }
        if templates == nil { loadTemplates(global: manager.globalConfig) }
    }

    private func add(_ template: WidgetTemplate, to manager: WidgetManager) -> String? {
        do {
            let file = try template.installCopy(in: manager.widgetsDirectory, taken: Set(manager.widgets.map(\.name)))
            let name = file.deletingPathExtension().lastPathComponent
            // In case a widget of this name was once taken off the desktop.
            manager.setEnabled(true, widgetNamed: name)
            manager.reload()
            return name
        } catch {
            onMoveError?(error)
            return nil
        }
    }

    /// Fills the Ready-Made section. A script runs for its picture only if it needs neither the
    /// network nor a permission.
    private func loadTemplates(global: GlobalConfig) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DeskWidgets-templates-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("widgets", isDirectory: true)
        var loaded: [(item: ShelfItem, controller: WidgetController?)] = []
        var started = 0
        for template in WidgetTemplate.all {
            guard let file = try? template.install(try template.definition(), in: folder),
                  let definition = try? WidgetParser.parse(file: file) else { continue }
            var controller: WidgetController?
            if DataCatalog.canPreviewWithoutAsking(definition, widgetFile: file) {
                let new = WidgetController(definition: definition, widgetFile: file, configDirectory: root,
                                           settings: RuntimeSettings(global))
                controller = new
                let delay = Double(started) * 0.15
                started += 1
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(delay))
                    if self?.templates?.folder == root { new.refresh() }
                }
            }
            let item = ShelfItem(name: definition.name, isOnDesktop: false, definition: definition,
                                 theme: WidgetTheme(global: global, definition: definition), file: file,
                                 store: controller?.store ?? WidgetStateStore(), hasProblem: false,
                                 template: template)
            loaded.append((item, controller))
        }
        templates = (root, loaded)
        windows.shelfModel.templates = loaded.map(\.item)
    }

    private func stopPreview(_ name: String) {
        guard let preview = previews.removeValue(forKey: name) else { return }
        preview.controller.stop()
        try? FileManager.default.removeItem(at: preview.folder)
    }

    private func stopPreviews() {
        for name in Array(previews.keys) { stopPreview(name) }
        windows.shelfModel.items = []
        templates?.items.forEach { $0.controller?.stop() }
        if let folder = templates?.folder { try? FileManager.default.removeItem(at: folder) }
        templates = nil
        windows.shelfModel.templates = []
    }
}
