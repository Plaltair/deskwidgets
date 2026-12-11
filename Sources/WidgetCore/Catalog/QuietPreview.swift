import Foundation

extension DataCatalog {
    /// Whether a widget's script can run just to draw a preview, without asking first: it is, byte for
    /// byte, one that comes with DeskWidgets, and it neither uses the internet nor makes macOS ask for
    /// a permission. A script of the user's never is.
    /// - Parameter widgetFile: The widget's file, which the script's path is relative to.
    public static func canPreviewWithoutAsking(_ definition: WidgetDefinition, widgetFile: URL) -> Bool {
        guard let script = definition.source?.script else { return false }
        let name = (script as NSString).lastPathComponent
        guard !all.contains(where: { $0.needsConsentToPreview && ($0.script == name || $0.controlScripts.contains(name)) }),
              let bundled = BundledFiles.url("scripts/\(name)"),
              let original = try? Data(contentsOf: bundled) else { return false }
        let file = URL(fileURLWithPath: script, relativeTo: widgetFile.deletingLastPathComponent())
        return (try? Data(contentsOf: file)) == original
    }
}
