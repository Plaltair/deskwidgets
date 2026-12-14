import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WidgetCore
import WidgetRuntime

/// Shows what a widget's package would hold, and saves it where the user says.
@MainActor
public final class ExportWindowController: NSObject, NSWindowDelegate {
    private let manager: WidgetManager
    private var window: NSWindow?

    public init(manager: WidgetManager) {
        self.manager = manager
    }

    public func export(widgetNamed name: String) {
        guard let widget = manager.widgets.first(where: { $0.name == name }) else { return }
        NSApp.activate(ignoringOtherApps: true)
        do {
            let model = try ExportModel(widgetFile: widget.file)
            window?.close()
            let view = ExportView(model: model,
                                  onAddFiles: { [weak self] in self?.addFiles(to: model) },
                                  onExport: { [weak self] in self?.save(model) },
                                  onClose: { [weak self] in self?.window?.close() })
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = L("Export Widget")
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 580, height: 600))
            window.delegate = self
            window.center()
            self.window = window
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        } catch {
            alert(L("Could not export “%@”", name), error)
        }
    }

    private func addFiles(to model: ExportModel) {
        let panel = NSOpenPanel()
        panel.directoryURL = model.widgetFile.deletingLastPathComponent()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = L("Choose files in “scripts” or “images”")
        if panel.runModal() == .OK { model.add(panel.urls) }
    }

    private func save(_ model: ExportModel) {
        let name = model.package.definition.name
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: WidgetPackage.fileExtension) { panel.allowedContentTypes = [type] }
        panel.nameFieldStringValue = "\(name).\(WidgetPackage.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.archive().write(to: url, options: .atomic)
            window?.close()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            alert(L("Could not export “%@”", name), error)
        }
    }

    private func alert(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    public func windowWillClose(_ notification: Notification) { window = nil }
}
