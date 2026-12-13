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
                Text(L("No widget with a script is running.")).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(of: WidgetDiagnostics.self) {
                    Group {
                        TableColumn(L("Widget")) { (row: WidgetDiagnostics) in Text(row.name).fontWeight(.medium) }.width(min: 100, ideal: 130)
                        TableColumn(L("Every")) { (row: WidgetDiagnostics) in Text(seconds(row.interval)) }.width(52)
                        TableColumn(L("Also on")) { (row: WidgetDiagnostics) in
                            Text(events(row.events)).help(events(row.events))
                        }.width(min: 80, ideal: 120)
                        TableColumn(L("By events")) { (row: WidgetDiagnostics) in Text(verbatim: "\(row.stats.eventRuns)").monospacedDigit() }.width(70)
                    }
                    Group {
                        TableColumn(L("Busy")) { (row: WidgetDiagnostics) in Text(percent(row.busyShare)).monospacedDigit() }.width(52)
                        TableColumn(L("Average")) { (row: WidgetDiagnostics) in Text(row.stats.averageRunTime.map(milliseconds) ?? "–").monospacedDigit() }.width(70)
                        TableColumn(L("Longest")) { (row: WidgetDiagnostics) in Text(row.stats.runs > 0 ? milliseconds(row.stats.longestRunTime) : "–").monospacedDigit() }.width(70)
                        TableColumn(L("Waited")) { (row: WidgetDiagnostics) in Text(row.stats.averageWait.map(milliseconds) ?? "–").monospacedDigit() }.width(66)
                    }
                    Group {
                        TableColumn(L("Runs")) { (row: WidgetDiagnostics) in Text(verbatim: "\(row.stats.runs)").monospacedDigit() }.width(56)
                        TableColumn(L("Skipped")) { (row: WidgetDiagnostics) in Text(verbatim: "\(row.stats.skipped)").monospacedDigit() }.width(60)
                        TableColumn(L("Errors")) { (row: WidgetDiagnostics) in Text(verbatim: "\(row.stats.failures)").monospacedDigit()
                            .foregroundStyle(row.stats.failures > 0 ? Color.red : Color.secondary) }.width(52)
                    }
                } rows: {
                    ForEach(current) { TableRow($0) }
                }
            }
            Text(summary).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(minWidth: 1000, minHeight: 280)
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
        let limitText = limit > 0 ? L("at most %lld at once", limit) : L("no limit")
        return L("Busy is the share of time a script is running (together %@ of one core, at most).", percent(total)) + " "
            + L("Now %lld running, %lld waiting (%@).", now.running, now.waiting, limitText) + " "
            + L("Waited is the time spent in the queue; Skipped counts reads that were late because the last one was still running.") + " "
            + L("To cost less: raise `interval`, or make the script faster.")
    }

    private func events(_ events: [SourceEvent]) -> String {
        events.map(\.title).formatted(.list(type: .and, width: .narrow))
    }

    private func seconds(_ value: TimeInterval) -> String {
        if value == SourceSpec.never { return L("Never") }
        return value >= 60 ? L("%lld min", Int(value / 60)) : value == value.rounded() ? L("%lld s", Int(value)) : L("%.1f s", value)
    }

    private func milliseconds(_ value: TimeInterval) -> String {
        value >= 1 ? L("%.1f s", value) : L("%lld ms", Int((value * 1000).rounded()))
    }

    private func percent(_ value: Double) -> String {
        value > 0 && value < 0.001 ? "<0.1%" : String(format: "%.1f%%", value * 100)
    }
}
