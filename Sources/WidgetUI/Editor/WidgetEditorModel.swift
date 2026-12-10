import Combine
import Foundation
import WidgetCore
import WidgetRuntime

/// The state of the "New Widget" window: the chosen template, the user's changes and a live preview.
@MainActor
final class WidgetEditorModel: ObservableObject {
    /// What the preview draws: the data it shows and the file images are looked up next to.
    struct Preview {
        let store: WidgetStateStore
        let file: URL
    }

    @Published private(set) var template: WidgetTemplate
    @Published var customization: WidgetCustomization
    /// The data source's options as typed, by option id.
    @Published var values: [String: String] = [:]
    @Published private(set) var preview: Preview?
    @Published var errorMessage: String?

    let globalConfig: GlobalConfig
    private let widgetsDirectory: URL
    private let existingNames: () -> Set<String>
    private var base: WidgetDefinition
    private var allowedLiveData: Set<String> = []
    private var previewedValues: [String: String] = [:]
    private var controller: WidgetController?
    /// Throwaway config folder the preview's scripts run in, so nothing touches the user's own.
    private let previewRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("deskwidgets-editor-\(UUID().uuidString)", isDirectory: true)

    init(widgetsDirectory: URL, globalConfig: GlobalConfig, existingNames: @escaping () -> Set<String>) {
        self.widgetsDirectory = widgetsDirectory
        self.globalConfig = globalConfig
        self.existingNames = existingNames
        let first = WidgetTemplate.all[0]
        template = first
        base = Self.definition(of: first)
        customization = WidgetCustomization(for: base)
        select(first)
    }

    /// The widget as it would be saved now.
    var definition: WidgetDefinition { customization.apply(to: base) }

    /// Live data is waiting for the user's agreement (internet or a macOS permission).
    var isAskingForLiveData: Bool { template.needsConsentToPreview && !allowedLiveData.contains(template.id) }

    /// The options differ from what the preview is showing.
    var isPreviewOutdated: Bool { values != previewedValues }

    var optionProblem: String? {
        template.dataSource?.options.lazy.compactMap { option in
            self.values[option.id].flatMap(option.problem(with:))
        }.first
    }

    var nameProblem: String? {
        let name = customization.name
        if !Scaffold.isValidName(name) { return "Use only letters, numbers, - and _" }
        if isTaken(name) { return "There is already a widget with this name" }
        return nil
    }

    var canSave: Bool { nameProblem == nil && optionProblem == nil }

    func select(_ new: WidgetTemplate) {
        template = new
        base = Self.definition(of: new)
        var fresh = WidgetCustomization(for: base)
        fresh.name = freeName(new.id)
        customization = fresh
        values = Dictionary(uniqueKeysWithValues: (new.dataSource?.options ?? []).map { ($0.id, $0.defaultValue) })
        errorMessage = nil
        reloadPreview()
    }

    func allowLiveData() {
        allowedLiveData.insert(template.id)
        reloadPreview()
    }

    /// Writes the scripts into a fresh folder and, if allowed, starts running them.
    func reloadPreview() {
        controller?.stop()
        controller = nil
        guard optionProblem == nil else { return }
        let root = previewRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            let file = try template.install(base, values: values, in: root.appendingPathComponent("widgets"))
            let installed = try WidgetParser.parse(file: file)
            let new = WidgetController(definition: installed, widgetFile: file, configDirectory: root,
                                       settings: RuntimeSettings(globalConfig))
            preview = Preview(store: new.store, file: file)
            previewedValues = values
            if !isAskingForLiveData {
                new.start()
                controller = new
            }
        } catch {
            preview = nil
            errorMessage = error.localizedDescription
        }
    }

    /// Adds the widget to the user's folder.
    /// - Returns: Its name, or `nil` if it could not be saved (see ``errorMessage``).
    func save() -> String? {
        guard canSave else { return nil }
        let definition = definition
        do {
            try template.install(definition, values: values, in: widgetsDirectory)
            return definition.name
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Stops the preview and removes its files.
    func close() {
        controller?.stop()
        controller = nil
        preview = nil
        try? FileManager.default.removeItem(at: previewRoot)
    }

    private func isTaken(_ name: String) -> Bool {
        existingNames().contains(name)
            || FileManager.default.fileExists(atPath: widgetsDirectory.appendingPathComponent("\(name).yaml").path)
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
            ?? WidgetDefinition(name: template.id, layout: LayoutNode(.text(TextSpec(value: "Template not found"))))
    }
}
