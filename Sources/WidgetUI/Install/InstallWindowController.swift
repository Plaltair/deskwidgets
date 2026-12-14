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
            let view = InstallView(model: model) { [weak self] in self?.window?.close() }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = L("Install Widget")
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 580, height: 560))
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

    public func windowWillClose(_ notification: Notification) { window = nil }
}
