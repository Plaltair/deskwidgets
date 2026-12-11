import WidgetCore
import XCTest
@testable import WidgetRuntime

final class ScriptGateTests: XCTestCase {
    func testNoMoreThanTheLimitRunAtOnce() async {
        let gate = ScriptGate()
        let counter = Counter()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    try? await gate.acquire(limit: 2)
                    await counter.enter()
                    try? await Task.sleep(nanoseconds: 30_000_000)
                    await counter.leave()
                    await gate.release()
                }
            }
        }
        let peak = await counter.peak
        let total = await counter.total
        XCTAssertEqual(total, 8, "everyone gets a turn")
        XCTAssertLessThanOrEqual(peak, 2)
        XCTAssertGreaterThan(peak, 1, "but they do run side by side up to the limit")
    }

    func testZeroMeansNoLimit() async throws {
        let gate = ScriptGate()
        for _ in 0..<5 { try await gate.acquire(limit: 0) }
        let load = await gate.load
        XCTAssertEqual(load.running, 5)
        XCTAssertEqual(load.waiting, 0)
    }

    func testACancelledWaiterGivesUpWithoutTakingAPlace() async throws {
        let gate = ScriptGate()
        try await gate.acquire(limit: 1)
        let waiter = Task { try await gate.acquire(limit: 1) }
        // Waits until it is queued.
        for _ in 0..<100 {
            if await gate.load.waiting == 1 { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        waiter.cancel()
        let result = await waiter.result
        XCTAssertThrowsError(try result.get())
        await gate.release()
        let load = await gate.load
        XCTAssertEqual(load.running, 0)
        XCTAssertEqual(load.waiting, 0)
    }

    func testStatsAddUp() {
        var stats = WidgetStats()
        XCTAssertNil(stats.averageRunTime)
        stats.record(runTime: 0.2, wait: 0.1, failed: false)
        stats.record(runTime: 0.4, wait: 0, failed: true)
        XCTAssertEqual(stats.runs, 2)
        XCTAssertEqual(stats.failures, 1)
        XCTAssertEqual(try XCTUnwrap(stats.averageRunTime), 0.3, accuracy: 0.0001)
        XCTAssertEqual(stats.longestRunTime, 0.4)
        XCTAssertEqual(try XCTUnwrap(stats.averageWait), 0.05, accuracy: 0.0001)
    }

    func testTheBusyShareIsCappedAtOne() {
        var stats = WidgetStats()
        stats.record(runTime: 5, wait: 0, failed: false)
        XCTAssertEqual(WidgetDiagnostics(name: "a", interval: 1, stats: stats, uptime: 10).busyShare, 0.5)
        XCTAssertEqual(WidgetDiagnostics(name: "a", interval: 1, stats: stats, uptime: 1).busyShare, 1)
        XCTAssertEqual(WidgetDiagnostics(name: "a", interval: 1, stats: stats, uptime: 0).busyShare, 0)
    }
}

private actor Counter {
    private var now = 0
    private(set) var peak = 0
    private(set) var total = 0
    func enter() { now += 1; total += 1; peak = max(peak, now) }
    func leave() { now -= 1 }
}
