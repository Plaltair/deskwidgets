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
    /// Numbers remembered for `sparkline`s that have a `value`, oldest first, by the expression they come from.
    /// Not `@Published`: ``trackSeries(_:)`` must be able to change it without telling anyone.
    public private(set) var series: [String: [Double]] = [:]
    private var seriesCapacity: [String: Int] = [:]

    private let resolver = TemplateResolver()
    /// The data as it was before the first optimistic change, until real data replaces it.
    private var dataBeforeOptimistic: TemplateValue?
    /// Counts optimistic changes. A run that started before one is stale and must not be shown.
    public private(set) var optimisticEpoch = 0

    public init(data: TemplateValue = .object([:])) {
        self.data = data
    }

    /// Starts remembering the numbers the layout's sparklines ask for (see ``LayoutNode/sparklineSeries``).
    ///
    /// Publishes nothing, because views call it while they are being built, and they read the result
    /// right after.
    public func trackSeries(_ wanted: [String: Int]) {
        guard wanted != seriesCapacity else { return }
        seriesCapacity = wanted
        series = series.filter { wanted[$0.key] != nil }
    }

    /// Stores new data. Does nothing visible when it equals the current data.
    public func update(_ value: TemplateValue) {
        remember(value)
        dataBeforeOptimistic = nil
        if value != data { data = value }
        if lastError != nil { lastError = nil }
        lastUpdate = Date()
    }

    /// Shows `patch` on top of the current data right away (the real data replaces it at the next update).
    public func applyOptimistic(_ patch: [String: TemplateValue]) {
        guard !patch.isEmpty, case .object(var object) = data else { return }
        if dataBeforeOptimistic == nil { dataBeforeOptimistic = data }
        for (key, value) in patch { object[key] = value }
        optimisticEpoch += 1
        data = .object(object)
    }

    private func remember(_ value: TemplateValue) {
        guard !seriesCapacity.isEmpty else { return }
        var next = series
        for (expression, capacity) in seriesCapacity {
            guard let number = OptimisticValue.evaluate(expression, in: value).asNumber else { continue }
            var values = next[expression] ?? []
            values.append(number)
            if values.count > capacity { values.removeFirst(values.count - capacity) }
            next[expression] = values
        }
        guard next != series else { return }
        objectWillChange.send()
        series = next
    }

    /// Takes the optimistic changes back, when the action they anticipated failed.
    public func revertOptimistic() {
        guard let before = dataBeforeOptimistic else { return }
        dataBeforeOptimistic = nil
        data = before
    }

    /// Evaluates a template or literal against the current data, keeping its type.
    public func evaluate(_ raw: String) -> TemplateValue {
        OptimisticValue.evaluate(raw, in: data)
    }

    public func fail(_ message: String) {
        if lastError != message { lastError = message }
    }

    /// Expands `{{ }}` templates in `raw` using the current data.
    public func resolve(_ raw: String) -> String {
        resolver.resolve(raw, context: data)
    }
}
