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
        // An app with a Dock icon, so a lost editor window can be found again. Back to a menu bar
        // app when the window closes.
        NSApp.setActivationPolicy(.regular)
        // `activate()` only asks, and a menu bar app is often refused: the window would open behind
        // the app in front. The user chose to open it, so it goes on top.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    /// Closes the window to make room for another widget, asking first if work would be lost.
    /// - Returns: `false` if the user wants to keep it.
    private func closeKeepingNoWork() -> Bool {
        if model?.hasEdits == true {
            bringForward()
            let alert = NSAlert()
            alert.messageText = L("Discard the changes in the open editor?")
            alert.addButton(withTitle: L("Keep Editing"))
            alert.addButton(withTitle: L("Discard Changes"))
            if alert.runModal() != .alertSecondButtonReturn { return false }
        }
        window?.close()
        return true
    }

    /// Closes the editor before widgets are arranged on the desktop, asking first if work would be lost.
    /// - Returns: `false` if the user wants to keep editing.
    public func closeForArranging() -> Bool {
        window == nil || closeKeepingNoWork()
    }

    private func makeModel(editing widget: LoadedWidget?) -> (WidgetEditorModel, NSViewController) {
        let model = WidgetEditorModel(widgetsDirectory: manager.widgetsDirectory,
                                      globalConfig: manager.globalConfig,
                                      existingNames: { [weak manager] in Set(manager?.widgets.map(\.name) ?? []) },
                                      editing: widget)
        let view = WidgetEditorView(model: model,
                                    onSave: { [weak self] in self?.save() },
                                    onCancel: { [weak self] in self?.window?.close() })
        return (model, NSHostingController(rootView: view))
    }

    private func makeWindow(editing widget: LoadedWidget?) {
        let (model, controller) = makeModel(editing: widget)
        let window = EditorWindow(contentViewController: controller)
        window.model = model
        window.title = widget.map { L("Edit %@", $0.name) } ?? L("Create Widget")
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
        NSApp.setActivationPolicy(.accessory)
    }
}

/// Sends the Edit menu's Undo and Redo to the editor, wherever the keyboard focus is.
private final class EditorWindow: NSWindow {
    weak var model: WidgetEditorModel?

    @objc func undo(_ sender: Any?) {
        // A field being typed in would keep showing its old text.
        makeFirstResponder(nil)
        model?.undo()
    }

    @objc func redo(_ sender: Any?) {
        makeFirstResponder(nil)
        model?.redo()
    }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)): return model?.canUndo == true
        case #selector(redo(_:)): return model?.canRedo == true
        default: return super.validateMenuItem(item)
        }
    }
}
