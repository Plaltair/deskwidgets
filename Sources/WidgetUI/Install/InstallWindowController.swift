import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WidgetCore
import WidgetRuntime

/// Asks for a `.deskwidget` file, shows what is in it and installs it if the user says so.
@MainActor
public final class InstallWindowController: NSObject, NSWindowDelegate {
    private let manager: WidgetManager
    private var window: NSWindow?

    public init(manager: WidgetManager) {
        self.manager = manager
    }

    public func chooseFile() {
        let panel = NSOpenPanel()
        if let type = UTType(filenameExtension: WidgetPackage.fileExtension) { panel.allowedContentTypes = [type] }
        panel.message = L("Choose a widget to install")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    /// Shows the package; nothing is written or run yet.
    public func open(_ url: URL) {
        NSApp.activate(ignoringOtherApps: true)
        do {
            let model = try InstallModel(package: WidgetPackage(contentsOf: url), manager: manager)
            window?.close()
            let view = InstallView(model: model, onInstall: { [weak self] in self?.install(model) },
                                   onClose: { [weak self] in self?.window?.close() })
            let host = NSHostingController(rootView: view)
            // The window grows and shrinks with the details.
            host.sizingOptions = .preferredContentSize
            let window = NSWindow(contentViewController: host)
            window.title = L("Install Widget")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        } catch {
            let alert = NSAlert()
            alert.messageText = L("Could not open “%@”", url.lastPathComponent)
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    /// Installs, then only says it is done.
    private func install(_ model: InstallModel) {
        model.install()
        guard let name = model.installed else { return }
        window?.close()
        let alert = NSAlert()
        alert.messageText = L("“%@” is installed", name)
        alert.informativeText = L("It is off: add it to the desktop in Manage Widgets, under Not Used.")
        alert.runModal()
    }

    public func windowWillClose(_ notification: Notification) { window = nil }
}
