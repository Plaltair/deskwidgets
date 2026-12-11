import AppKit
import ServiceManagement
import WidgetCore
import WidgetRuntime
import WidgetUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let presenter = DesktopPresenter()
    private var manager: WidgetManager?
    private var statusItem: NSStatusItem?
    private var editor: WidgetEditorWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item

        let manager = WidgetManager(configDirectory: ConfigPaths.configDirectory())
        manager.delegate = presenter
        presenter.onUpdate = { [weak self] manager in self?.rebuildMenu(manager) }
        presenter.onMoveError = { error in
            let alert = NSAlert()
            alert.messageText = "Could not save the change to the widget"
            alert.informativeText = (error as? WidgetError)?.description ?? error.localizedDescription
            NSApp.activate()
            alert.runModal()
        }
        presenter.windows.onEdit = { [weak self] name in self?.editor?.edit(widgetNamed: name) }
        // Only off the desktop: its name in the menu brings it back.
        presenter.windows.onRemove = { [weak manager] name in manager?.setEnabled(false, widgetNamed: name) }
        presenter.windows.onDoneArranging = { [weak self] in self?.toggleMoving() }
        self.manager = manager
        editor = WidgetEditorWindowController(manager: manager)
        NSApp.mainMenu = Self.mainMenu()
        rebuildMenu(manager)
        manager.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        manager?.stop()
    }

    // MARK: Menu

    private func rebuildMenu(_ manager: WidgetManager) {
        let issues = manager.issues
        statusItem?.button?.image = NSImage(
            systemSymbolName: issues.isEmpty ? "square.grid.2x2" : "exclamationmark.triangle",
            accessibilityDescription: issues.isEmpty ? "DeskWidgets" : "DeskWidgets, \(issues.count) problem(s)")

        let menu = NSMenu()
        menu.addItem(header("Widgets"))
        let widgets = manager.widgets
        if widgets.isEmpty {
            let none = NSMenuItem(title: "No widgets yet", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        let withScriptError = Set(issues.filter { $0.kind == .script }.map(\.file))
        for widget in widgets {
            let warn = withScriptError.contains(widget.file) ? "⚠︎ " : ""
            let item = NSMenuItem(title: warn + widget.name, action: #selector(toggleWidget(_:)), keyEquivalent: "")
            item.target = self
            item.state = widget.isEnabled ? .on : .off
            item.representedObject = widget.name
            menu.addItem(item)
        }

        if !issues.isEmpty {
            menu.addItem(.separator())
            let errors = NSMenuItem(title: "Errors (\(issues.count))", action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            for issue in issues {
                let title = issue.text.count > 90 ? String(issue.text.prefix(90)) + "…" : issue.text
                let entry = NSMenuItem(title: title, action: #selector(openIssue(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = issue.file
                entry.toolTip = issue.text + "\nClick to open the file."
                submenu.addItem(entry)
            }
            errors.submenu = submenu
            menu.addItem(errors)
        }

        menu.addItem(.separator())
        let new = action("New Widget…", #selector(newWidget))
        new.keyEquivalent = "n"
        menu.addItem(new)
        if !widgets.isEmpty {
            let edit = NSMenuItem(title: "Edit Widget", action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            for widget in widgets {
                let entry = action(widget.name, #selector(editWidget(_:)))
                entry.representedObject = widget.name
                submenu.addItem(entry)
            }
            edit.submenu = submenu
            menu.addItem(edit)
            let move = action("Move Widgets", #selector(toggleMoving))
            move.state = presenter.windows.isArranging ? .on : .off
            move.toolTip = "Drag widgets to a new place (they snap into line; hold ⌘ to move freely), "
                + "resize them by their edges, edit them or take them off the desktop, then press Done or Esc."
            menu.addItem(move)
            let delete = NSMenuItem(title: "Delete Widget", action: nil, keyEquivalent: "")
            let deletable = NSMenu()
            for widget in widgets {
                let entry = action(widget.name + "…", #selector(deleteWidget(_:)))
                entry.representedObject = widget.name
                deletable.addItem(entry)
            }
            delete.submenu = deletable
            menu.addItem(delete)
        }
        let reload = action("Reload All", #selector(reloadAll))
        reload.keyEquivalent = "r"
        menu.addItem(reload)
        menu.addItem(action("Open Config Folder", #selector(openConfigFolder)))
        menu.addItem(.separator())
        let login = action("Start at Login", #selector(toggleStartAtLogin))
        login.identifier = Self.startAtLogin
        menu.addItem(login)
        menu.delegate = self
        let quit = action("Quit DeskWidgets", #selector(quit))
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
        item.toolTip = item.state == .mixed ? "Allow DeskWidgets in System Settings > General > Login Items." : nil
    }

    /// A menu bar app shows no main menu, but without one the usual keys (⌘C, ⌘V, ⌘W…) do nothing
    /// in the editor window.
    private static func mainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: NSSelectorFromString("redo:"), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let main = NSMenu()
        // The first menu is the app's own; it stays empty.
        main.addItem(NSMenuItem())
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }

    private func header(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ selector: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }

    // MARK: Actions

    @objc private func toggleWidget(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let manager else { return }
        manager.setEnabled(!manager.isEnabled(name), widgetNamed: name)
    }

    @objc private func openIssue(_ sender: NSMenuItem) {
        guard let file = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(file)
    }

    @objc private func newWidget() { editor?.show() }

    @objc private func editWidget(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        editor?.edit(widgetNamed: name)
    }

    @objc private func deleteWidget(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        confirmDelete(widgetNamed: name)
    }

    private func confirmDelete(widgetNamed name: String) {
        guard let manager else { return }
        let confirm = NSAlert()
        confirm.messageText = "Delete the widget “\(name)”?"
        confirm.informativeText = "Its file is moved to the Trash. Scripts and pictures stay in the config folder."
        confirm.addButton(withTitle: "Move to Trash").hasDestructiveAction = true
        confirm.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        do {
            try manager.delete(widgetNamed: name)
            editor?.widgetWasDeleted(named: name)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not delete “\(name)”"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func toggleMoving() {
        guard let manager else { return }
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
            alert.messageText = "Could not change Start at Login"
            alert.informativeText = error.localizedDescription
                + "\nYou can also add DeskWidgets in System Settings > General > Login Items."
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

    @objc private func quit() { NSApp.terminate(nil) }
}
