import Foundation
import WidgetCore

/// Lets only a few widget scripts run at the same moment. The others wait their turn, so a desktop with many
/// widgets (or one whose scripts all start together, as after a wake-up) does not start dozens of processes at once.
///
/// Only the periodic reads wait here. A script started by a click never does: the user is waiting for it.
public actor ScriptGate {
    public static let shared = ScriptGate()

    private var limit = Int.max
    private var running = 0
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Void, Error>)] = []

    /// Scripts running now, and scripts waiting for a place.
    public var load: (running: Int, waiting: Int) { (running, waiters.count) }

    /// Waits until fewer than `limit` scripts run (`0` or less means no limit), then takes a place.
    /// Every successful call must be paired with ``release()``. Throws `CancellationError` when cancelled while waiting.
    public func acquire(limit newLimit: Int) async throws {
        limit = newLimit <= 0 ? .max : newLimit
        if running < limit && waiters.isEmpty {
            running += 1
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiters.append((id, continuation))
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    /// Gives the place back and lets the next one in.
    public func release() {
        running = max(0, running - 1)
        admit()
    }

    private func cancel(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }

    private func admit() {
        while running < limit, !waiters.isEmpty {
            running += 1
            waiters.removeFirst().continuation.resume()
        }
    }
}

/// What a widget's data script has cost since it started, for the Diagnostics window.
public struct WidgetStats: Equatable, Sendable {
    /// Finished reads, and how many of them failed.
    public var runs = 0
    public var failures = 0
    /// Ticks skipped because the previous read was still going.
    public var skipped = 0
    /// Reads started by an event of `source.on`.
    public var eventRuns = 0
    /// Time scripts were actually running (not waiting for a place).
    public var totalRunTime: TimeInterval = 0
    public var lastRunTime: TimeInterval?
    public var longestRunTime: TimeInterval = 0
    /// Time spent waiting for a place in the ``ScriptGate``.
    public var totalWait: TimeInterval = 0
    public var lastRun: Date?

    public init() {}

    public var averageRunTime: TimeInterval? { runs > 0 ? totalRunTime / Double(runs) : nil }
    public var averageWait: TimeInterval? { runs > 0 ? totalWait / Double(runs) : nil }

    mutating func record(runTime: TimeInterval, wait: TimeInterval, failed: Bool, at date: Date = Date()) {
        runs += 1
        if failed { failures += 1 }
        totalRunTime += runTime
        lastRunTime = runTime
        longestRunTime = max(longestRunTime, runTime)
        totalWait += wait
        lastRun = date
    }
}

/// One line of the Diagnostics window.
public struct WidgetDiagnostics: Identifiable, Equatable, Sendable {
    public var name: String
    public var interval: TimeInterval
    public var stats: WidgetStats
    /// How long the widget has been running.
    public var uptime: TimeInterval
    public var events: [SourceEvent] = []
    public var id: String { name }

    /// The share of the time its script was running: the closest thing to "how much does this widget cost".
    public var busyShare: Double { uptime > 0 ? min(1, stats.totalRunTime / uptime) : 0 }
}
