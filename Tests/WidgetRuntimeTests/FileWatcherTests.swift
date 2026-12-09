import XCTest
@testable import WidgetRuntime

@MainActor
final class FileWatcherTests: XCTestCase {
    func testReportsChangesInsideDirectory() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dw-fw-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        var seen: [String] = []
        let watcher = FileWatcher(directories: [dir], latency: 0.1) { seen.append(contentsOf: $0.map(\.lastPathComponent)) }
        XCTAssertTrue(watcher.start())
        defer { watcher.stop() }
        try await Task.sleep(nanoseconds: 400_000_000)
        try "x".write(to: dir.appendingPathComponent("hello.yaml"), atomically: true, encoding: .utf8)
        let ok = await waitUntil(timeout: 5) { seen.contains("hello.yaml") }
        XCTAssertTrue(ok, "saw: \(seen)")
    }

    func testStopSilencesTheWatcher() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dw-fw-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        var count = 0
        let watcher = FileWatcher(directories: [dir], latency: 0.1) { _ in count += 1 }
        watcher.start()
        watcher.stop()
        try "x".write(to: dir.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(count, 0)
    }

    func testEmptyDirectoryListDoesNotStart() {
        XCTAssertFalse(FileWatcher(directories: []) { _ in }.start())
    }
}
