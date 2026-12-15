import AppKit
import Combine
import Foundation
import WidgetCore
import WidgetRuntime

/// The state of the editor window: the widget being made or changed, the user's changes and a live preview.
@MainActor
final class WidgetEditorModel: ObservableObject {
    /// What the preview draws: the data it shows and the file images are looked up next to.
    struct Preview {
        let store: WidgetStateStore
        let file: URL
    }

    /// A widget that already exists and is being changed.
    struct Original {
        let name: String
        let file: URL
        let definition: WidgetDefinition
        /// The file is the editor's own work, so it can be updated. Otherwise a copy is made, so that
        /// nothing written by hand is lost.
        let canOverwrite: Bool
        /// The catalog entry its script is, if it is one, and the options the script has.
        let dataSource: DataSource?
        let values: [String: String]
        /// It is on the desktop, so its script is already running.
        let isRunning: Bool
    }

    /// Everything undo brings back.
    private struct Snapshot {
        var template: WidgetTemplate?
        var base: WidgetDefinition
        var dataSource: DataSource?
        var customScript: CustomScript?
        var customization: WidgetCustomization
        var pictures: PictureFiles
        var values: [String: String]
        var selection: LayoutPath
        var hasEdits: Bool

        func hasSameData(as other: Snapshot) -> Bool {
            base.source == other.base.source && dataSource == other.dataSource
                && customScript == other.customScript && values == other.values
        }

        func hasSameWidget(as other: Snapshot) -> Bool {
            template == other.template && base == other.base && customization == other.customization
                && pictures == other.pictures && hasSameData(as: other)
        }
    }

    /// `nil` when making a new widget.
    private(set) var original: Original?
    /// The template it started from; `nil` for a blank widget.
    @Published private(set) var template: WidgetTemplate? { willSet { willChangeWidget() } }
    /// The widget before ``customization``: this is what editing the elements changes.
    @Published private(set) var base: WidgetDefinition { willSet { willChangeWidget() } }
    /// The catalog entry behind the data, if there is one.
    @Published private(set) var dataSource: DataSource? { willSet { willChangeWidget() } }
    @Published var customization: WidgetCustomization { willSet { willChangeWidget() } }
    /// A script the user chose for the data, instead of a catalog entry.
    @Published private(set) var customScript: CustomScript? { willSet { willChangeWidget() } }
    /// What a script outside the catalog printed, so its values can be picked by name.
    @Published private var scriptData: DataSource?
    /// Pictures chosen from outside the widgets folder, copied there on save.
    @Published private(set) var pictures = PictureFiles() { willSet { willChangeWidget() } }
    /// The data source's options as typed, by option id.
    @Published var values: [String: String] = [:] { willSet { willChangeWidget() } }
    /// The element being edited.
    @Published var selection: LayoutPath = [] { didSet { isDeselected = false } }
    /// Nothing is selected: ``selection`` is the whole widget, where new elements go, but it is not shown as chosen.
    @Published private(set) var isDeselected = false
    @Published private(set) var preview: Preview?
    @Published var errorMessage: String?
    /// The elements or the data were changed, so switching template would lose work.
    private(set) var hasEdits = false
    @Published private var history = EditHistory<Snapshot>()
    /// What the widget was before the changes being made right now.
    private var beforeChange: Snapshot?
    /// Those changes add, remove or replace things, so they are an undo step of their own.
    private var isStructuralChange = false
    private var isRecording = false
    /// The preview is being resized: all of it is one undo step.
    private var isResizing = false

    let globalConfig: GlobalConfig
    private let widgetsDirectory: URL
    private let existingNames: () -> Set<String>
    private var allowedLiveData: Set<String> = []
    private var previewedValues: [String: String] = [:]
    private var controller: WidgetController?
    private var dataSubscription: AnyCancellable?
    /// The variables of DeskWidgets (`mac.*`) the preview's store is being kept current for.
    private var watchedMacVariables: (store: ObjectIdentifier, variables: Set<MacVariable>)?
    private var changeSubscription: AnyCancellable?
    /// Throwaway config folder the preview's scripts run in, so nothing touches the user's own.
    private let previewRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("deskwidgets-editor-\(UUID().uuidString)", isDirectory: true)

    init(widgetsDirectory: URL, globalConfig: GlobalConfig, existingNames: @escaping () -> Set<String>,
         editing widget: LoadedWidget? = nil) {
        self.widgetsDirectory = widgetsDirectory
        self.globalConfig = globalConfig
        self.existingNames = existingNames
        let first = WidgetTemplate.all[0]
        let start = widget?.definition ?? Self.definition(of: first)
        base = start
        customization = WidgetCustomization(for: start)
        if let widget { open(widget) } else { select(first) }
        isRecording = true
        // The elements can start or stop reading a variable at any edit.
        changeSubscription = objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.keepMacVariablesCurrent() }
        }
    }

    // MARK: Undo

    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }

    func undo() {
        recordChange()
        if let earlier = history.undo(from: snapshot) { restore(earlier) }
    }

    func redo() {
        recordChange()
        if let later = history.redo(from: snapshot) { restore(later) }
    }

    private var snapshot: Snapshot {
        Snapshot(template: template, base: base, dataSource: dataSource, customScript: customScript,
                 customization: customization, pictures: pictures, values: values, selection: selection,
                 hasEdits: hasEdits)
    }

    /// Called before anything changes. One action may change several things, so the step is recorded
    /// once they are all done.
    private func willChangeWidget() {
        guard isRecording, beforeChange == nil else { return }
        beforeChange = snapshot
        DispatchQueue.main.async { [weak self] in self?.recordChange() }
    }

    private func recordChange() {
        guard !isResizing, let before = beforeChange else { return }
        beforeChange = nil
        let structural = isStructuralChange
        isStructuralChange = false
        let now = snapshot
        guard !before.hasSameWidget(as: now) else { return }
        // Typing and dragging a slider arrive as many changes of one thing.
        var group: String?
        if !structural, before.dataSource == now.dataSource, before.customScript == now.customScript {
            if before.base != now.base {
                group = "element \(now.selection)"
            } else if before.customization != now.customization {
                group = "widget"
            } else if before.values != now.values {
                group = "options"
            }
        }
        history.record(before, group: group)
    }

    private func restore(_ state: Snapshot) {
        let reload = !state.hasSameData(as: snapshot)
        isRecording = false
        template = state.template
        base = state.base
        dataSource = state.dataSource
        customScript = state.customScript
        customization = state.customization
        pictures = state.pictures
        values = state.values
        selection = state.base.layout.node(at: state.selection) == nil ? [] : state.selection
        hasEdits = state.hasEdits
        errorMessage = nil
        isRecording = true
        if reload { reloadPreview() }
    }

    private func open(_ widget: LoadedWidget) {
        let script = widget.definition.source.map {
            URL(fileURLWithPath: ($0.script as NSString).expandingTildeInPath,
                relativeTo: widget.file.deletingLastPathComponent())
        }
        let match = script.flatMap(DataCatalog.match(script:))
        let canOverwrite = WidgetInstaller.isAsTheEditorWroteIt(widget.file)
        original = Original(name: widget.name, file: widget.file, definition: widget.definition,
                            canOverwrite: canOverwrite, dataSource: match?.source, values: match?.values ?? [:],
                            isRunning: widget.isEnabled)
        dataSource = match?.source
        values = match?.values ?? [:]
        if !canOverwrite { customization.name = freeName("\(widget.name)-copy") }
        reloadPreview()
    }

    /// The data is still the one the widget came with, so its own script can be used.
    private var hasOriginalData: Bool {
        guard let original, customScript == nil else { return false }
        // Only the script matters here: how often and on what it runs can change.
        return base.source?.script == original.definition.source?.script && values == original.values
    }

    /// The widget as it would be saved now.
    var definition: WidgetDefinition {
        var result = customization.apply(to: base)
        // A click-through widget ignores the mouse, so its buttons would never work.
        if result.layout.isInteractive { result.clickThrough = false }
        return result
    }

    /// The values the elements can show, from the catalog or read from the user's script.
    var elementData: DataSource? { dataSource ?? scriptData }

    /// Whether the template or widget being edited came with a script outside the catalog.
    var hasOwnData: Bool {
        if let original { return original.dataSource == nil && original.definition.source != nil }
        guard let template, template.dataSource == nil else { return false }
        return Self.definition(of: template).source != nil
    }

    /// Live data is waiting for the user's agreement (internet or a macOS permission).
    var isAskingForLiveData: Bool {
        // A widget that is on the desktop already runs this script.
        if let original, original.isRunning, hasOriginalData { return false }
        // A script outside the catalog could do anything, so it waits for a yes too.
        let needsConsent = customScript != nil
            || (dataSource?.needsConsentToPreview ?? (original != nil && base.source != nil))
        return needsConsent && !allowedLiveData.contains(consentKey)
    }

    var consentNotice: String {
        if let customScript {
            return L("Showing live data runs %@ on your Mac. Only run scripts you trust.", customScript.name)
        }
        return dataSource?.notice ?? L("This widget runs its own script. It will run when you show the live data.")
    }

    private var consentKey: String { customScript.map { "script:\($0.file.path)" } ?? dataSource?.id ?? "own-script" }

    /// The options differ from what the preview is showing.
    var isPreviewOutdated: Bool { values != previewedValues }

    var optionProblem: String? {
        dataSource?.options.lazy.compactMap { option in
            self.values[option.id].flatMap(option.problem(with:))
        }.first
    }

    var nameProblem: String? {
        let name = customization.name
        if let original, original.canOverwrite, name == original.name { return nil }
        if !Scaffold.isValidName(name) { return L("Use only letters, numbers, - and _") }
        if isTaken(name) { return L("There is already a widget with this name") }
        return nil
    }

    /// What the engine would object to in the elements, such as a button with nothing on it.
    var layoutProblem: String? {
        let lacksPicture = base.layout.outline.contains { entry in
            if case .image(let spec) = entry.node.kind { return spec.path.isEmpty }
            return false
        }
        if lacksPicture { return L("Choose a file for the picture") }
        var candidate = definition
        candidate.name = "widget"
        do {
            _ = try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: candidate))
            return nil
        } catch let error as WidgetError {
            return error.message
        } catch {
            return error.localizedDescription
        }
    }

    var canSave: Bool { nameProblem == nil && optionProblem == nil && layoutProblem == nil }

    /// Leaves no element selected.
    func deselect() {
        selection = []
        isDeselected = true
    }

    // MARK: Starting point

    /// Starts over from a template, or from a blank widget.
    func select(_ new: WidgetTemplate?) {
        willChangeWidget()
        isStructuralChange = true
        template = new
        customScript = nil
        pictures = PictureFiles()
        base = new.map(Self.definition(of:)) ?? Self.blank
        dataSource = new?.dataSource
        var fresh = WidgetCustomization(for: base)
        fresh.name = freeName(new?.id ?? "widget")
        customization = fresh
        selection = []
        hasEdits = false
        errorMessage = nil
        resetValues()
        reloadPreview()
    }

    /// Takes the data from another catalog entry, or from nowhere.
    func setDataSource(_ source: DataSource?) {
        dataSource = source
        customScript = nil
        hasEdits = true
        if let original, let source, source.id == original.dataSource?.id {
            // Back to what the widget had, with its own script and timing.
            base.source = original.definition.source
            values = original.values
        } else {
            base.source = source?.sourceSpec
            resetValues()
        }
        reloadPreview()
    }

    /// Goes back to the script of the template or widget being edited, after picking other data.
    func restoreOwnData() {
        guard dataSource != nil || customScript != nil || base.source == nil,
              let own = original?.definition.source ?? template.map(Self.definition(of:))?.source else { return }
        dataSource = original?.dataSource
        customScript = nil
        base.source = own
        values = original?.values ?? [:]
        reloadPreview()
    }

    /// Takes the data from a script of the user's own.
    func useScript(_ file: URL) {
        do {
            let script = try CustomScript(file: file, widgetFolder: widgetFolder)
            // Changing the file keeps the timing; a catalog entry's timing is not the script's.
            let interval = customScript == nil ? 5 : base.source?.interval ?? 5
            let events = customScript == nil ? [] : base.source?.on ?? []
            customScript = script
            dataSource = nil
            values = [:]
            base.source = SourceSpec(script: script.scriptPath,
                                     interval: interval,
                                     timeout: 10,
                                     on: events)
            hasEdits = true
            errorMessage = nil
            reloadPreview()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// How the script's output is read, and how often it runs.
    func setScript(format: SourceFormat? = nil, interval: TimeInterval? = nil) {
        if let format { base.source?.format = format }
        if let interval { base.source?.interval = interval }
        hasEdits = true
        reloadPreview()
    }

    /// What runs the script besides its interval.
    func setEvents(_ events: [SourceEvent]) {
        base.source?.on = events
        // "Never" only makes sense with an event left.
        if events.isEmpty, base.source?.interval == SourceSpec.never {
            base.source?.interval = dataSource?.interval ?? 300
        }
        hasEdits = true
        reloadPreview()
    }

    /// Adds a file or folder to watch: relative to the widget's folder when it is near, else from home.
    func watch(_ url: URL) {
        let path = url.standardizedFileURL.path
        let config = widgetsDirectory.deletingLastPathComponent().standardizedFileURL.path + "/"
        let up = widgetFolder.standardizedFileURL == widgetsDirectory.standardizedFileURL ? "../" : "../../"
        let written = path.hasPrefix(config)
            ? up + path.dropFirst(config.count)
            : (path as NSString).abbreviatingWithTildeInPath
        let events = base.source?.on ?? []
        if !events.contains(.file(written)) { setEvents(events + [.file(written)]) }
    }

    // MARK: Size

    /// The fixed width or height of the whole widget, in points as seen on screen (after "Size").
    /// `nil` fits the content.
    subscript(size side: WritableKeyPath<Style, Double?>) -> Double? {
        get { base.layout.style[keyPath: side].map { ($0 * customization.scale).rounded() } }
        set {
            let value = newValue.map { min(max($0, 20), 4000) / customization.scale }
            edit { $0.style[keyPath: side] = value.map { ($0 * 10).rounded() / 10 } }
        }
    }

    func beginResize() {
        recordChange()
        isResizing = true
    }

    func endResize() {
        isResizing = false
        isStructuralChange = true
        recordChange()
    }

    // MARK: Elements

    var selectedNode: LayoutNode { base.layout.node(at: selection) ?? base.layout }

    /// The values the selected element can show. Inside a list, they are those of one entry.
    var availableFields: [DataField] {
        for length in stride(from: selection.count - 1, through: 0, by: -1) {
            guard case .list(let list)? = base.layout.node(at: Array(selection.prefix(length)))?.kind else { continue }
            if let field = elementData?.listFields.first(where: { $0.value == list.items }),
               case .list(let itemFields) = field.kind {
                return itemFields
            }
            return []
        }
        return elementData?.fields ?? []
    }

    func replaceSelected(with node: LayoutNode) {
        edit { $0.update(at: selection) { $0 = node } }
    }

    func add(_ type: ElementType) {
        if type == .console {
            let alert = NSAlert()
            alert.messageText = L("Add a console to this widget?")
            alert.informativeText = L("A console is a real shell on your desktop: what you type in it runs on your Mac with your permissions, and anyone at your unlocked Mac can use it.")
            alert.addButton(withTitle: L("Add Console"))
            alert.addButton(withTitle: L("Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        let element = type.make(with: elementData)
        edit(structural: true) { selection = $0.insert(element, at: selection) }
    }

    func removeSelected() {
        edit(structural: true) { selection = $0.remove(at: selection) }
    }

    func moveSelected(by offset: Int) {
        edit(structural: true) { selection = $0.move(at: selection, by: offset) }
    }

    func duplicateSelected() {
        let copy = selectedNode
        edit(structural: true) { selection = $0.insert(copy, at: selection.isEmpty ? [] : duplicationPoint) }
    }

    /// Shows a file in the selected picture.
    func choosePicture(_ file: URL) {
        var node = selectedNode
        guard case .image(var spec) = node.kind else { return }
        do {
            spec.path = try pictures.add(file, folder: widgetFolder)
            node.kind = .image(spec)
            replaceSelected(with: node)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Where the widget's file is, or is going to be.
    private var widgetFolder: URL {
        original?.file.deletingLastPathComponent()
            ?? widgetsDirectory.appendingPathComponent(definition.name, isDirectory: true)
    }

    /// Inserting at a container puts the copy inside it, so a container is copied from its last neighbor.
    private var duplicationPoint: LayoutPath {
        selectedNode.acceptsChildren ? Array(selection.dropLast()) : selection
    }

    private func edit(structural: Bool = false, _ change: (inout LayoutNode) -> Void) {
        // Before the change moves the selection.
        willChangeWidget()
        if structural { isStructuralChange = true }
        var layout = base.layout
        change(&layout)
        base.layout = layout
        hasEdits = true
    }

    // MARK: Preview

    func allowLiveData() {
        allowedLiveData.insert(consentKey)
        reloadPreview()
    }

    /// Writes the data script into a fresh folder and, if allowed, starts running it.
    func reloadPreview() {
        controller?.stop()
        controller = nil
        dataSubscription = nil
        watchedMacVariables = nil
        scriptData = nil
        guard optionProblem == nil else { return }
        let root = previewRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        // Only the data is needed: the preview draws the elements itself, as they are edited.
        let dataOnly = WidgetDefinition(name: "preview", source: base.source, layout: LayoutNode(.spacer(minLength: nil)))
        do {
            let file: URL
            let installed: WidgetDefinition
            if let customScript {
                // One in the widgets folder runs where it is; any other runs from a copy.
                let inPlace = customScript.pathInWidgetFolder != nil
                let folder = inPlace ? widgetFolder : root.appendingPathComponent("widgets/preview")
                var data = dataOnly
                if !inPlace { data.source?.script = try customScript.copy(to: folder) }
                file = folder.appendingPathComponent("preview.yaml")
                installed = data
            } else if let original, hasOriginalData {
                // Its script is where it is, and so are its pictures.
                file = original.file
                installed = dataOnly
            } else {
                file = try WidgetInstaller.install(dataOnly, dataSource: dataSource, values: values,
                                                   pictures: template?.id, in: root.appendingPathComponent("widgets"))
                installed = try WidgetParser.parse(file: file)
            }
            let new = WidgetController(definition: installed, widgetFile: file, configDirectory: root,
                                       settings: RuntimeSettings(globalConfig))
            new.store.trackSeries(definition.layout.sparklineSeries)
            preview = Preview(store: new.store, file: file)
            keepMacVariablesCurrent()
            previewedValues = values
            if dataSource == nil, let script = base.source?.script {
                let name = (script as NSString).lastPathComponent
                dataSubscription = new.store.$data.removeDuplicates().sink { [weak self] output in
                    MainActor.assumeIsolated {
                        let described = DataSource.describing(output, scriptName: name)
                        let useful = described.fields.isEmpty ? nil : described
                        if self?.scriptData != useful { self?.scriptData = useful }
                    }
                }
            }
            if !isAskingForLiveData {
                new.start()
                controller = new
            }
        } catch {
            preview = nil
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Saving

    /// What saving did, so the desktop can be updated to match.
    struct Saved {
        let name: String
        /// A widget the new one takes the place of, to be turned off.
        let replaces: String?
        /// Turn it on: it is new.
        let isNew: Bool
    }

    /// Adds the widget to the user's folder, or updates it.
    /// - Returns: `nil` if it could not be saved (see ``errorMessage``).
    func save() -> Saved? {
        guard canSave else { return nil }
        do {
            let definition = try pictures.copy(for: self.definition, to: widgetFolder)
            guard let original else {
                try WidgetInstaller.install(definition, dataSource: dataSource, values: values,
                                            script: customScript, pictures: template?.id, in: widgetsDirectory)
                return Saved(name: definition.name, replaces: nil, isNew: true)
            }
            let file = try original.canOverwrite
                ? original.file
                : WidgetInstaller.prepareCopy(of: original.file, named: definition.name)
            try WidgetInstaller.save(definition, to: file, overwriting: original.canOverwrite,
                                     newData: hasOriginalData ? nil : dataSource, values: values,
                                     script: customScript)
            let renamed = definition.name != original.name
            return Saved(name: definition.name, replaces: renamed ? original.name : nil, isNew: renamed)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Stops the preview and removes its files.
    /// The preview's controller only knows the data script, not the elements, so it cannot tell which
    /// variables of DeskWidgets they read. This keeps them current for the elements being edited.
    private func keepMacVariablesCurrent() {
        guard let store = preview?.store else { return }
        let variables = definition.layout.macVariables
        if let watched = watchedMacVariables, watched.store == ObjectIdentifier(store),
           watched.variables == variables { return }
        watchedMacVariables = (ObjectIdentifier(store), variables)
        MacClock.shared.subscribe(store, to: variables)
        MacSystem.shared.subscribe(store, to: variables)
    }

    func close() {
        changeSubscription = nil
        if let store = preview?.store {
            MacClock.shared.unsubscribe(store)
            MacSystem.shared.unsubscribe(store)
        }
        watchedMacVariables = nil
        dataSubscription = nil
        controller?.stop()
        controller = nil
        preview = nil
        try? FileManager.default.removeItem(at: previewRoot)
    }

    // MARK: Helpers

    private func resetValues() {
        values = Dictionary(uniqueKeysWithValues: (dataSource?.options ?? []).map { ($0.id, $0.defaultValue) })
    }

    private func isTaken(_ name: String) -> Bool {
        existingNames().contains(name)
            || WidgetLayout.isTaken(name, in: widgetsDirectory)
    }

    private func freeName(_ base: String) -> String {
        var candidate = base
        var number = 2
        while isTaken(candidate) {
            candidate = "\(base)\(number)"
            number += 1
        }
        return candidate
    }

    private static func definition(of template: WidgetTemplate) -> WidgetDefinition {
        // The templates are bundled and tested; the fallback only keeps the window usable if one is broken.
        (try? template.definition())
            ?? WidgetDefinition(name: template.id, layout: LayoutNode(.text(TextSpec(value: L("Template not found")))))
    }

    /// A panel with a title and the time, to build on. It runs no script: the time is a variable of DeskWidgets.
    private static var blank: WidgetDefinition {
        let title = LayoutNode(.text(TextSpec(value: L("My widget"), font: FontSpec(size: 15, weight: .semibold))))
        let time = LayoutNode(.text(TextSpec(value: "{{ mac.time | date('HH:mm') }}",
                                             font: FontSpec(size: 28, weight: .semibold, design: .rounded))))
        return WidgetDefinition(
            name: "widget", position: .topRight, offset: Offset(x: -24, y: 24),
            layout: LayoutNode(.vstack(StackSpec(spacing: 4, alignment: .leading, children: [title, time])),
                               style: Style(padding: Insets(all: 16),
                                            background: BackgroundSpec(material: .hudWindow, radius: 14))))
    }
}
