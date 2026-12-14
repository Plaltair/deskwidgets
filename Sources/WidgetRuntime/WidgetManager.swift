import Combine
import Foundation
import WidgetCore

/// A widget that is loaded from disk and (if enabled) running.
public struct LoadedWidget: Identifiable {
    public var id: String { name }
    public let name: String
    public let file: URL
    public let definition: WidgetDefinition
    public let controller: WidgetController
    public let isEnabled: Bool
}

/// A problem the user should know about.
public struct Issue: Equatable, Identifiable, Sendable {
    public enum Kind: Sendable { case config, script, placement }
    public let kind: Kind
    /// File to open to fix it.
    public let file: URL
    public let line: Int?
    /// Full message, ready to show.
    public let text: String
    public var id: String { "\(kind)-\(file.path)" }
}

/// Receives what the manager decides to show. The UI layer implements it.
@MainActor
public protocol WidgetManagerDelegate: AnyObject {
    /// A widget is new, was changed, or was re-enabled: (re)create its window.
    func widgetManager(_ manager: WidgetManager, show widget: LoadedWidget)
    /// A widget was removed or disabled: close its window.
    func widgetManager(_ manager: WidgetManager, hideWidgetNamed name: String)
    /// The widget list or the issues changed (refresh menus).
    func widgetManagerDidUpdate(_ manager: WidgetManager)
}

/// Loads widgets from the config folder and keeps them in sync with the files (hot reload).
///
/// - Editing, adding or removing `widgets/*.yaml` or `config.yaml` is picked up automatically.
/// - A file that fails to parse **keeps its last valid version running**; the error is listed in ``issues``.
/// - Only widgets whose definition actually changed are restarted.
@MainActor
public final class WidgetManager {
    private struct Entry {
        var file: URL
        var definition: WidgetDefinition
        var controller: WidgetController
        var errorSubscription: AnyCancellable?
    }

    public weak var delegate: WidgetManagerDelegate?
    public let configDirectory: URL
    public let widgetsDirectory: URL
    public private(set) var globalConfig = GlobalConfig()

    private let onlyFile: URL?
    private let defaults: UserDefaults
    private var entries: [String: Entry] = [:]
    private var fileIssues: [String: Issue] = [:]
    private var scriptIssues: [String: Issue] = [:]
    private var configIssue: Issue?
    private var placementWarnings: [String: String] = [:]
    private var disabled: Set<String>
    private var watcher: FileWatcher?
    private nonisolated static let disabledKey = "DeskWidgets.disabledWidgets"
    /// Where the app keeps its settings, for a tool that is not the app.
    public nonisolated static let appDefaultsSuite = "com.pierluca.deskwidgets"

    /// Records that a widget is off without loading anything, for a widget about to be written.
    public nonisolated static func turnOff(_ name: String, in defaults: UserDefaults) {
        let off = Set(defaults.stringArray(forKey: disabledKey) ?? []).union([name])
        defaults.set(off.sorted(), forKey: disabledKey)
        defaults.synchronize()
    }

    /// - Parameters:
    ///   - configDirectory: Folder holding `config.yaml` and `widgets/`.
    ///   - onlyFile: When set, manage just this widget file (used by `deskwidgets run`).
    ///   - defaults: Where the enabled/disabled choice is remembered.
    public init(configDirectory: URL, onlyFile: URL? = nil, defaults: UserDefaults = .standard) {
        self.configDirectory = configDirectory
        self.widgetsDirectory = configDirectory.appendingPathComponent("widgets", isDirectory: true)
        self.onlyFile = onlyFile
        self.defaults = defaults
        self.disabled = Set(defaults.stringArray(forKey: Self.disabledKey) ?? [])
    }

    // MARK: State

    /// Loaded widgets, sorted by name.
    public var widgets: [LoadedWidget] {
        entries.values
            .map { LoadedWidget(name: $0.definition.name, file: $0.file, definition: $0.definition,
                                controller: $0.controller, isEnabled: !disabled.contains($0.definition.name)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The most scripts that read data at the same moment (`0` = no limit).
    public var maxConcurrentScripts: Int { globalConfig.maxConcurrentScripts }

    /// What each running widget's data script costs, the most expensive first.
    public var diagnostics: [WidgetDiagnostics] {
        let now = Date()
        return entries.values
            .filter { isEnabled($0.definition.name) && $0.controller.isStarted }
            .compactMap { entry -> WidgetDiagnostics? in
                guard let source = entry.definition.source, let since = entry.controller.startedAt else { return nil }
                return WidgetDiagnostics(name: entry.definition.name, interval: source.interval,
                                         stats: entry.controller.stats, uptime: now.timeIntervalSince(since),
                                         events: source.on)
            }
            .sorted { $0.busyShare != $1.busyShare ? $0.busyShare > $1.busyShare : $0.name < $1.name }
    }

    /// Everything currently wrong: config errors first, then script errors, then widgets placed off screen.
    public var issues: [Issue] {
        let config = ([configIssue].compactMap { $0 } + fileIssues.values.sorted { $0.text < $1.text })
        let placement = entries.values
            .filter { isEnabled($0.definition.name) }
            .compactMap { entry in
                placementWarnings[entry.definition.name].map {
                    Issue(kind: .placement, file: entry.file, line: nil, text: $0)
                }
            }
            .sorted { $0.text < $1.text }
        return config + scriptIssues.values.sorted { $0.text < $1.text } + placement
    }

    /// Records that a widget is (or no longer is) outside its display. Called by the UI layer,
    /// which is the one that knows the real window size and screens.
    public func setPlacementWarning(_ message: String?, forWidgetNamed name: String) {
        guard placementWarnings[name] != message else { return }
        placementWarnings[name] = message
        delegate?.widgetManagerDidUpdate(self)
    }

    public func isEnabled(_ name: String) -> Bool { !disabled.contains(name) }

    // MARK: Lifecycle

    /// Creates the folders if needed, loads everything and starts watching for changes.
    public func start() {
        try? FileManager.default.createDirectory(at: widgetsDirectory, withIntermediateDirectories: true)
        reload()
        guard watcher == nil else { return }
        let roots = [configDirectory] + (onlyFile.map { [$0.deletingLastPathComponent()] } ?? [])
        let watcher = FileWatcher(directories: roots.filter { FileManager.default.fileExists(atPath: $0.path) }) { [weak self] paths in
            MainActor.assumeIsolated { self?.filesChanged(paths) }
        }
        watcher.start()
        self.watcher = watcher
    }

    /// Stops watching and running; closes every window.
    public func stop() {
        watcher?.stop()
        watcher = nil
        for entry in entries.values {
            entry.controller.stop()
            delegate?.widgetManager(self, hideWidgetNamed: entry.definition.name)
        }
        entries = [:]
    }

    /// Enables or disables a widget; the choice is remembered.
    public func setEnabled(_ enabled: Bool, widgetNamed name: String) {
        if enabled { disabled.remove(name) } else { disabled.insert(name) }
        defaults.set(disabled.sorted(), forKey: Self.disabledKey)
        if let entry = entries.values.first(where: { $0.definition.name == name }) {
            if enabled {
                entry.controller.start()
                delegate?.widgetManager(self, show: loaded(entry))
            } else {
                entry.controller.stop()
                delegate?.widgetManager(self, hideWidgetNamed: name)
            }
        }
        delegate?.widgetManagerDidUpdate(self)
    }

    /// Removes a widget by moving it to the Trash, so it can be recovered: its folder, or, for a single
    /// file, only the file, as other widgets may use the scripts and pictures.
    /// - Parameter trash: How to dispose of the file; tests replace it.
    public func delete(widgetNamed name: String,
                       trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) throws {
        guard let entry = entries.values.first(where: { $0.definition.name == name }) else { return }
        try trash(WidgetLayout.hasOwnFolder(entry.file) ? entry.file.deletingLastPathComponent() : entry.file)
        // A new widget with the same name starts enabled.
        disabled.remove(name)
        defaults.set(disabled.sorted(), forKey: Self.disabledKey)
        reload()
    }

    // MARK: Reloading

    private func filesChanged(_ paths: [URL]) {
        let config = normalized(configDirectory)
        let widgetsDir = normalized(widgetsDirectory)
        let relevant = paths.contains { url in
            let path = normalized(url)
            let parent = normalized(url.deletingLastPathComponent())
            if path == config || path == widgetsDir { return true }
            if parent == config, url.lastPathComponent == "config.yaml" { return true }
            if let only = onlyFile { return path == normalized(only) }
            // A widget's folder appearing or going, or a widget file. Not what scripts write beside one.
            if parent == widgetsDir { return ["", "yaml", "yml"].contains(url.pathExtension.lowercased()) }
            return url.lastPathComponent == WidgetLayout.fileName
                && normalized(url.deletingLastPathComponent().deletingLastPathComponent()) == widgetsDir
        }
        if relevant { reload() }
    }

    private func normalized(_ url: URL) -> String { url.resolvingSymlinksInPath().standardizedFileURL.path }

    /// Re-reads all files now. Called automatically on changes; also bound to "Reload All".
    public func reload() {
        // `deskwidgets install` turns a widget off from another process, just before writing its file.
        disabled = Set(defaults.stringArray(forKey: Self.disabledKey) ?? [])
        let restartAll = loadGlobalConfig()
        let files = widgetFiles()
        var present = Set<String>()
        var claimedNames: [String: URL] = [:]

        for file in files {
            let key = normalized(file)
            present.insert(key)
            let definition: WidgetDefinition
            do {
                definition = try WidgetParser.parse(file: file)
            } catch {
                fileIssues[key] = issue(.config, file: file, error: error)
                if let old = entries[key] { claimedNames[old.definition.name] = file }  // last good keeps its name
                continue
            }
            if let other = claimedNames[definition.name] {
                let error = WidgetError(file: WidgetLayout.label(file),
                                        message: "duplicate widget name '\(definition.name)' (already used by \(WidgetLayout.label(other)))")
                fileIssues[key] = issue(.config, file: file, error: error)
                continue
            }
            claimedNames[definition.name] = file
            fileIssues[key] = nil
            apply(definition, file: file, key: key, force: restartAll)
        }

        for (key, entry) in entries where !present.contains(key) {
            entry.controller.stop()
            delegate?.widgetManager(self, hideWidgetNamed: entry.definition.name)
            entries[key] = nil
            scriptIssues[key] = nil
        }
        fileIssues = fileIssues.filter { present.contains($0.key) }
        delegate?.widgetManagerDidUpdate(self)
    }

    private func widgetFiles() -> [URL] {
        if let onlyFile { return FileManager.default.fileExists(atPath: onlyFile.path) ? [onlyFile] : [] }
        return WidgetLayout.files(in: widgetsDirectory)
    }

    /// Returns `true` when the effective settings changed and every widget must restart.
    private func loadGlobalConfig() -> Bool {
        let file = configDirectory.appendingPathComponent("config.yaml")
        guard FileManager.default.fileExists(atPath: file.path) else {
            configIssue = nil
            return replaceConfig(GlobalConfig())
        }
        do {
            let config = try GlobalConfigParser.parse(file: file)
            configIssue = nil
            return replaceConfig(config)
        } catch {
            configIssue = issue(.config, file: file, error: error)  // keep the last valid settings
            return false
        }
    }

    private func replaceConfig(_ config: GlobalConfig) -> Bool {
        guard config != globalConfig else { return false }
        globalConfig = config
        return true
    }

    private func apply(_ definition: WidgetDefinition, file: URL, key: String, force: Bool) {
        var reusedStore: WidgetStateStore?
        if let existing = entries[key] {
            if existing.definition == definition, !force { return }
            existing.controller.stop()
            if existing.definition.name != definition.name {
                delegate?.widgetManager(self, hideWidgetNamed: existing.definition.name)
            }
            // Keep the data on screen while the same script restarts.
            if existing.definition.source == definition.source { reusedStore = existing.controller.store }
        }
        let controller = WidgetController(definition: definition, widgetFile: file, configDirectory: configDirectory,
                                          settings: RuntimeSettings(globalConfig), store: reusedStore)
        let subscription = controller.store.$lastError.sink { [weak self] message in
            MainActor.assumeIsolated { self?.scriptError(message, key: key, file: file, name: definition.name) }
        }
        entries[key] = Entry(file: file, definition: definition, controller: controller, errorSubscription: subscription)
        if isEnabled(definition.name) {
            controller.start()
            delegate?.widgetManager(self, show: LoadedWidget(name: definition.name, file: file, definition: definition,
                                                             controller: controller, isEnabled: true))
        } else {
            delegate?.widgetManager(self, hideWidgetNamed: definition.name)
        }
    }

    private func scriptError(_ message: String?, key: String, file: URL, name: String) {
        let new = message.map { Issue(kind: .script, file: file, line: nil, text: "\(name): \($0)") }
        guard scriptIssues[key] != new else { return }
        scriptIssues[key] = new
        delegate?.widgetManagerDidUpdate(self)
    }

    private func loaded(_ entry: Entry) -> LoadedWidget {
        LoadedWidget(name: entry.definition.name, file: entry.file, definition: entry.definition,
                     controller: entry.controller, isEnabled: isEnabled(entry.definition.name))
    }

    private func issue(_ kind: Issue.Kind, file: URL, error: Error) -> Issue {
        if let e = error as? WidgetError { return Issue(kind: kind, file: file, line: e.line, text: e.description) }
        return Issue(kind: kind, file: file, line: nil, text: "\(WidgetLayout.label(file)): error: \(error.localizedDescription)")
    }
}
