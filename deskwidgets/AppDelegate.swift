import AppKit
import ServiceManagement
import SwiftUI
import WidgetCore
import WidgetRuntime
import WidgetUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let presenter = DesktopPresenter()
    private var manager: WidgetManager?
    private var statusItem: NSStatusItem?
    private var editor: WidgetEditorWindowController?
    private var installer: InstallWindowController?
    private var exporter: ExportWindowController?
    /// Files opened before the app finished launching.
    private var filesToInstall: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item

        let manager = WidgetManager(configDirectory: ConfigPaths.configDirectory())
        manager.delegate = presenter
        presenter.onUpdate = { [weak self] manager in self?.rebuildMenu(manager) }
        presenter.onMoveError = { error in
            let alert = NSAlert()
            alert.messageText = L("Could not save the change to the widget")
            alert.informativeText = (error as? WidgetError)?.description ?? error.localizedDescription
            NSApp.activate()
            alert.runModal()
        }
        presenter.windows.onEdit = { [weak self] name in self?.editor?.edit(widgetNamed: name) }
        // Only off the desktop: it stays in the shelf.
        presenter.windows.onRemove = { [weak manager] name in manager?.setEnabled(false, widgetNamed: name) }
        presenter.windows.onDelete = { [weak self] name in self?.confirmDelete(widgetNamed: name) }
        presenter.windows.onExport = { [weak self] name in self?.exporter?.export(widgetNamed: name) }
        presenter.windows.onNew = { [weak self] in self?.newWidget() }
        presenter.windows.onDoneArranging = { [weak self] in self?.toggleMoving() }
        self.manager = manager
        editor = WidgetEditorWindowController(manager: manager)
        NSApp.mainMenu = Self.mainMenu()
        rebuildMenu(manager)
        manager.start()
        installer = InstallWindowController(manager: manager)
        exporter = ExportWindowController(manager: manager)
        filesToInstall.forEach { installer?.open($0) }
        filesToInstall = []
    }

    /// A `.deskwidget` file opened from the Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let installer else { return filesToInstall += urls }
        urls.forEach { installer.open($0) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Brings back the windows moved aside while editing widgets.
        presenter.windows.isArranging = false
        manager?.stop()
    }

    // MARK: Menu

    private func rebuildMenu(_ manager: WidgetManager) {
        let issues = manager.issues
        statusItem?.button?.image = NSImage(
            systemSymbolName: issues.isEmpty ? "square.grid.2x2" : "exclamationmark.triangle",
            accessibilityDescription: issues.isEmpty ? L("DeskWidgets") : L("DeskWidgets, %lld problem(s)", issues.count))

        let menu = NSMenu()
        let edit = action(L("Manage Widgets…"), #selector(toggleMoving))
        edit.state = presenter.windows.isArranging ? .on : .off
        edit.toolTip = L("Add widgets to the desktop or take them off, move and resize them, then press Done or Esc.")
        menu.addItem(edit)
        let new = action(L("New Widget…"), #selector(newWidget))
        new.keyEquivalent = "n"
        menu.addItem(new)
        menu.addItem(action(L("Install Widget…"), #selector(installWidget)))

        if !issues.isEmpty {
            menu.addItem(.separator())
            let errors = NSMenuItem(title: L("Errors (%lld)", issues.count), action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            for issue in issues {
                let title = issue.text.count > 90 ? String(issue.text.prefix(90)) + "…" : issue.text
                let entry = NSMenuItem(title: title, action: #selector(openIssue(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = issue.file
                entry.toolTip = issue.text + "\n" + L("Click to open the file.")
                submenu.addItem(entry)
            }
            errors.submenu = submenu
            menu.addItem(errors)
        }

        menu.addItem(.separator())
        let reload = action(L("Reload All"), #selector(reloadAll))
        reload.keyEquivalent = "r"
        menu.addItem(reload)
        menu.addItem(action(L("Open Config Folder"), #selector(openConfigFolder)))
        menu.addItem(action(L("Diagnostics…"), #selector(showDiagnostics)))
        menu.addItem(.separator())
        let login = action(L("Start at Login"), #selector(toggleStartAtLogin))
        login.identifier = Self.startAtLogin
        menu.addItem(login)
        menu.delegate = self
        let quit = action(L("Quit DeskWidgets"), #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
        statusItem?.menu = menu
    }

    private static let startAtLogin = NSUserInterfaceItemIdentifier("startAtLogin")

    /// The choice can also be changed in System Settings, so it is read each time the menu opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let item = menu.items.first(where: { $0.identifier == Self.startAtLogin }) else { return }
        switch SMAppService.mainApp.status {
        case .enabled: item.state = .on
        case .requiresApproval: item.state = .mixed
        default: item.state = .off
        }
        item.toolTip = item.state == .mixed ? L("Allow DeskWidgets in System Settings > General > Login Items.") : nil
    }

    /// A menu bar app shows no main menu, but without one the usual keys (⌘C, ⌘V, ⌘W…) do nothing
    /// in the editor window.
    private static func mainMenu() -> NSMenu {
        let edit = NSMenu(title: L("Edit"))
        edit.addItem(withTitle: L("Undo"), action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        edit.addItem(withTitle: L("Redo"), action: NSSelectorFromString("redo:"), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(withTitle: L("Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let main = NSMenu()
        // The first menu is the app's own; it stays empty.
        main.addItem(NSMenuItem())
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }

    private func action(_ title: String, _ selector: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }

    // MARK: Actions

    @objc private func openIssue(_ sender: NSMenuItem) {
        guard let file = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(file)
    }

    @objc private func newWidget() {
        // The editor and the shelf are not used together.
        if presenter.windows.isArranging { toggleMoving() }
        editor?.show()
    }

    @objc private func installWidget() { installer?.chooseFile() }

    private func confirmDelete(widgetNamed name: String) {
        guard let manager else { return }
        let confirm = NSAlert()
        confirm.messageText = L("Delete the widget “%@”?", name)
        let ownFolder = manager.widgets.first { $0.name == name }.map { WidgetLayout.hasOwnFolder($0.file) } ?? false
        confirm.informativeText = ownFolder
            ? L("Its folder, with its scripts and pictures, is moved to the Trash.")
            : L("Its file is moved to the Trash. Scripts and pictures stay in the config folder.")
        confirm.addButton(withTitle: L("Move to Trash")).hasDestructiveAction = true
        confirm.addButton(withTitle: L("Cancel"))
        NSApp.activate()
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        do {
            try manager.delete(widgetNamed: name)
            editor?.widgetWasDeleted(named: name)
        } catch {
            let alert = NSAlert()
            alert.messageText = L("Could not delete “%@”", name)
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func toggleMoving() {
        guard let manager else { return }
        // The editor would show a widget that is about to be moved.
        if !presenter.windows.isArranging, editor?.closeForArranging() == false { return }
        presenter.windows.isArranging.toggle()
        rebuildMenu(manager)
    }

    @objc private func toggleStartAtLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = L("Could not change Start at Login")
            alert.informativeText = error.localizedDescription
                + "\n" + L("You can also add DeskWidgets in System Settings > General > Login Items.")
            NSApp.activate()
            alert.runModal()
        }
    }

    @objc private func reloadAll() { manager?.reload() }

    @objc private func openConfigFolder() {
        guard let manager else { return }
        try? FileManager.default.createDirectory(at: manager.widgetsDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(manager.configDirectory)
    }

    private var diagnosticsWindow: NSWindow?

    @objc private func showDiagnostics() {
        if let window = diagnosticsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        guard let manager else { return }
        let view = DiagnosticsView(rows: { [weak manager] in manager?.diagnostics ?? [] },
                                   load: { await ScriptGate.shared.load },
                                   limit: manager.maxConcurrentScripts)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = L("Widget Diagnostics")
        window.styleMask = [.titled, .closable, .resizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 1040, height: 340))
        window.center()
        diagnosticsWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
