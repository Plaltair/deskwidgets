import SwiftUI
import WidgetCore
import WidgetRuntime

/// What each widget's script costs: how often it runs, how long it takes and how much of the time it is busy.
public struct DiagnosticsView: View {
    private let rows: () -> [WidgetDiagnostics]
    private let load: () async -> (running: Int, waiting: Int)
    private let limit: Int
    @State private var current: [WidgetDiagnostics] = []
    @State private var now: (running: Int, waiting: Int) = (0, 0)

    /// - Parameters:
    ///   - rows: Reads the current numbers; called about every two seconds.
    ///   - load: How many scripts run and wait right now.
    ///   - limit: The most scripts allowed to run at once (`0` = no limit).
    public init(rows: @escaping () -> [WidgetDiagnostics], load: @escaping () async -> (running: Int, waiting: Int), limit: Int) {
        self.rows = rows; self.load = load; self.limit = limit
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if current.isEmpty {
                Text("No widget with a script is running.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(current) {
                    TableColumn("Widget") { Text($0.name).fontWeight(.medium) }.width(min: 100, ideal: 130)
                    TableColumn("Every") { Text(seconds($0.interval)) }.width(52)
                    TableColumn("Busy") { Text(percent($0.busyShare)).monospacedDigit() }.width(52)
                    TableColumn("Average") { Text($0.stats.averageRunTime.map(milliseconds) ?? "–").monospacedDigit() }.width(70)
                    TableColumn("Longest") { Text($0.stats.runs > 0 ? milliseconds($0.stats.longestRunTime) : "–").monospacedDigit() }.width(70)
                    TableColumn("Waited") { Text($0.stats.averageWait.map(milliseconds) ?? "–").monospacedDigit() }.width(66)
                    TableColumn("Runs") { Text("\($0.stats.runs)").monospacedDigit() }.width(56)
                    TableColumn("Skipped") { Text("\($0.stats.skipped)").monospacedDigit() }.width(60)
                    TableColumn("Errors") { Text("\($0.stats.failures)").monospacedDigit()
                        .foregroundStyle($0.stats.failures > 0 ? Color.red : Color.secondary) }.width(52)
                }
            }
            Text(summary).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(minWidth: 820, minHeight: 280)
        .task {
            while !Task.isCancelled {
                current = rows()
                now = await load()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var summary: String {
        let total = current.reduce(0) { $0 + $1.busyShare }
        let limitText = limit > 0 ? "at most \(limit) at once" : "no limit"
        return "Busy is the share of time a script is running (together \(percent(total)) of one core, at most). "
            + "Now \(now.running) running, \(now.waiting) waiting (\(limitText)). "
            + "Waited is the time spent in the queue; Skipped counts reads that were late because the last one was still running. "
            + "To cost less: raise `interval`, or make the script faster."
    }

    private func seconds(_ value: TimeInterval) -> String {
        value >= 60 ? "\(Int(value / 60)) min" : value == value.rounded() ? "\(Int(value)) s" : String(format: "%.1f s", value)
    }

    private func milliseconds(_ value: TimeInterval) -> String {
        value >= 1 ? String(format: "%.1f s", value) : "\(Int((value * 1000).rounded())) ms"
    }

    private func percent(_ value: Double) -> String {
        value > 0 && value < 0.001 ? "<0.1%" : String(format: "%.1f%%", value * 100)
    }
}
