import AppKit
import SwiftUI
import WidgetRuntime

/// Opens the "New Widget" window and adds what the user makes there to the manager.
@MainActor
public final class WidgetEditorWindowController: NSObject, NSWindowDelegate {
    private let manager: WidgetManager
    private var window: NSWindow?
    private var model: WidgetEditorModel?

    public init(manager: WidgetManager) {
        self.manager = manager
    }

    /// Shows the window, bringing it forward if it is already open.
    public func show() {
        if window == nil { makeWindow() }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() {
        let model = WidgetEditorModel(widgetsDirectory: manager.widgetsDirectory,
                                      globalConfig: manager.globalConfig,
                                      existingNames: { [weak manager] in Set(manager?.widgets.map(\.name) ?? []) })
        let view = WidgetEditorView(model: model,
                                    onSave: { [weak self] in self?.save() },
                                    onCancel: { [weak self] in self?.window?.close() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "New Widget"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 1000, height: 640))
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.model = model
        self.window = window
    }

    private func save() {
        guard let name = model?.save() else { return }
        // A widget with this name may have been turned off before and then deleted.
        manager.setEnabled(true, widgetNamed: name)
        manager.reload()
        window?.close()
    }

    public func windowWillClose(_ notification: Notification) {
        model?.close()
        model = nil
        window = nil
    }
}
