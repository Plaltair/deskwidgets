import AppKit
import SwiftUI
import WidgetRuntime

/// Opens the editor window and gives what the user makes or changes there to the manager.
@MainActor
public final class WidgetEditorWindowController: NSObject, NSWindowDelegate {
    private let manager: WidgetManager
    private var window: NSWindow?
    private var model: WidgetEditorModel?

    public init(manager: WidgetManager) {
        self.manager = manager
    }

    /// Shows the window to make a new widget, bringing it forward if it is already open.
    public func show() {
        if model?.original != nil, !closeKeepingNoWork() { return }
        if window == nil { makeWindow(editing: nil) }
        bringForward()
    }

    /// Shows the window with an existing widget in it.
    public func edit(widgetNamed name: String) {
        guard let widget = manager.widgets.first(where: { $0.name == name }) else { return }
        if model?.original?.name != name {
            if window != nil, !closeKeepingNoWork() { return }
            makeWindow(editing: widget)
        }
        bringForward()
    }

    /// Closes the editor if it has the deleted widget in it, so saving cannot bring it back.
    public func widgetWasDeleted(named name: String) {
        if model?.original?.name == name { window?.close() }
    }

    private func bringForward() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Closes the window to make room for another widget, asking first if work would be lost.
    /// - Returns: `false` if the user wants to keep it.
    private func closeKeepingNoWork() -> Bool {
        if model?.hasEdits == true {
            bringForward()
            let alert = NSAlert()
            alert.messageText = "Discard the changes in the open editor?"
            alert.addButton(withTitle: "Keep Editing")
            alert.addButton(withTitle: "Discard Changes")
            if alert.runModal() != .alertSecondButtonReturn { return false }
        }
        window?.close()
        return true
    }

    private func makeWindow(editing widget: LoadedWidget?) {
        let model = WidgetEditorModel(widgetsDirectory: manager.widgetsDirectory,
                                      globalConfig: manager.globalConfig,
                                      existingNames: { [weak manager] in Set(manager?.widgets.map(\.name) ?? []) },
                                      editing: widget)
        let view = WidgetEditorView(model: model,
                                    onSave: { [weak self] in self?.save() },
                                    onCancel: { [weak self] in self?.window?.close() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = widget.map { "Edit \($0.name)" } ?? "New Widget"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 1000, height: 640))
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.model = model
        self.window = window
    }

    private func save() {
        guard let saved = model?.save() else { return }
        if let replaced = saved.replaces { manager.setEnabled(false, widgetNamed: replaced) }
        // A widget with this name may have been turned off before and then deleted.
        if saved.isNew { manager.setEnabled(true, widgetNamed: saved.name) }
        manager.reload()
        window?.close()
    }

    public func windowWillClose(_ notification: Notification) {
        model?.close()
        model = nil
        window = nil
    }
}
