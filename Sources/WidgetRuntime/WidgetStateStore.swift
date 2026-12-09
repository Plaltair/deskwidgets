import Combine
import Foundation
import WidgetCore

/// Latest data from a widget's script, observed by the widget's views.
///
/// Values are published only when they actually change, so an unchanged script result
/// causes no redraw.
@MainActor
public final class WidgetStateStore: ObservableObject {
    /// Last successfully parsed script output.
    @Published public private(set) var data: TemplateValue
    /// Message about the most recent failure, cleared by the next success. The last good `data` is kept.
    @Published public private(set) var lastError: String?
    public private(set) var lastUpdate: Date?

    private let resolver = TemplateResolver()

    public init(data: TemplateValue = .object([:])) {
        self.data = data
    }

    /// Stores new data. Does nothing visible when it equals the current data.
    public func update(_ value: TemplateValue) {
        if value != data { data = value }
        if lastError != nil { lastError = nil }
        lastUpdate = Date()
    }

    public func fail(_ message: String) {
        if lastError != message { lastError = message }
    }

    /// Expands `{{ }}` templates in `raw` using the current data.
    public func resolve(_ raw: String) -> String {
        resolver.resolve(raw, context: data)
    }
}
