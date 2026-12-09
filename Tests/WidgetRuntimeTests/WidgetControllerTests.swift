import Combine
import WidgetCore
import XCTest
@testable import WidgetRuntime

@MainActor
final class WidgetControllerTests: XCTestCase {
    private func controller(_ folder: TempFolder, script: String, interval: TimeInterval = 0.5,
                            timeout: TimeInterval = 5, format: SourceFormat = .json) -> WidgetController {
        let definition = WidgetDefinition(
            name: "t", source: SourceSpec(script: script, interval: interval, timeout: timeout, format: format),
            layout: LayoutNode(.spacer(minLength: nil)))
        return WidgetController(definition: definition, widgetFile: folder.url.appendingPathComponent("t.yaml"),
                                configDirectory: folder.url)
    }

    func testPublishesScriptData() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", #"echo '{"n": 7}'"#)
        let c = controller(folder, script: "./a.sh")
        c.start()
        defer { c.stop() }
        let ok = await waitUntil { c.store.data != .object([:]) }
        XCTAssertTrue(ok)
        XCTAssertEqual(c.store.data, .object(["n": .number(7)]))
        XCTAssertEqual(c.store.resolve("n={{ n }}"), "n=7")
        XCTAssertNil(c.store.lastError)
    }

    func testTextFormat() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", "echo hello")
        let c = controller(folder, script: "./a.sh", format: .text)
        c.start()
        defer { c.stop() }
        _ = await waitUntil { c.store.lastUpdate != nil }
        XCTAssertEqual(c.store.resolve("{{ text }}"), "hello")
    }

    func testInvalidOutputKeepsLastGoodData() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", """
        if [ -f "$DESKWIDGETS_CONFIG_DIR/ran" ]; then echo 'not json'; else touch "$DESKWIDGETS_CONFIG_DIR/ran"; echo '{"n": 1}'; fi
        """)
        let c = controller(folder, script: "./a.sh")
        var reported: [String] = []
        c.onError = { reported.append($0) }
        c.start()
        defer { c.stop() }
        let sawError = await waitUntil(timeout: 6) { c.store.lastError != nil }
        XCTAssertTrue(sawError)
        XCTAssertTrue(c.store.lastError?.contains("valid JSON") == true)
        XCTAssertEqual(c.store.data, .object(["n": .number(1)]), "last good data must stay")
        try await Task.sleep(nanoseconds: 1_200_000_000)
        XCTAssertEqual(reported.count, 1, "the same error must be reported once")
    }

    func testRecoversAfterError() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", """
        if [ -f "$DESKWIDGETS_CONFIG_DIR/ran" ]; then echo '{"ok": true}'; else touch "$DESKWIDGETS_CONFIG_DIR/ran"; exit 2; fi
        """)
        let c = controller(folder, script: "./a.sh")
        c.start()
        defer { c.stop() }
        let sawError = await waitUntil { c.store.lastError != nil }
        XCTAssertTrue(sawError)
        let recovered = await waitUntil(timeout: 6) { c.store.lastError == nil && c.store.data != .object([:]) }
        XCTAssertTrue(recovered)
    }

    func testTimeoutIsReported() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", "sleep 30")
        let c = controller(folder, script: "./a.sh", timeout: 0.5)
        c.start()
        defer { c.stop() }
        let ok = await waitUntil(timeout: 6) { c.store.lastError != nil }
        XCTAssertTrue(ok)
        XCTAssertTrue(c.store.lastError?.contains("took longer than") == true)
    }

    func testRunsNeverOverlap() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", """
        echo start >> "$DESKWIDGETS_CONFIG_DIR/log"
        sleep 1.2
        echo end >> "$DESKWIDGETS_CONFIG_DIR/log"
        echo '{}'
        """)
        let c = controller(folder, script: "./a.sh", interval: 0.5)
        c.start()
        try await Task.sleep(nanoseconds: 3_000_000_000)
        c.stop()
        try await Task.sleep(nanoseconds: 300_000_000)
        let events = folder.read("log").split(separator: "\n").map(String.init)
        var open = 0
        for e in events {
            open += e == "start" ? 1 : -1
            XCTAssertLessThanOrEqual(open, 1, "two runs were active at the same time: \(events)")
        }
        let starts = events.filter { $0 == "start" }.count
        XCTAssertGreaterThanOrEqual(starts, 1)
        XCTAssertLessThanOrEqual(starts, 3, "ticks during a run must be skipped (\(starts) starts)")
    }

    func testStopCancelsRunAndHaltsTimer() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", "echo x >> \"$DESKWIDGETS_CONFIG_DIR/log\"\nsleep 30")
        let c = controller(folder, script: "./a.sh", timeout: 30)
        c.start()
        _ = await waitUntil { !folder.read("log").isEmpty }
        c.stop()
        XCTAssertFalse(c.isStarted)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertEqual(folder.read("log").split(separator: "\n").count, 1, "no new runs after stop")
    }

    func testScriptOutsideWidgetFolderIsRejected() async throws {
        let outer = try TempFolder()
        try outer.script("evil.sh", "touch \"$DESKWIDGETS_CONFIG_DIR/pwned\"\necho '{}'")
        let inner = outer.url.appendingPathComponent("w", isDirectory: true)
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        let definition = WidgetDefinition(name: "t", source: SourceSpec(script: "../evil.sh"),
                                          layout: LayoutNode(.spacer(minLength: nil)))
        let c = WidgetController(definition: definition, widgetFile: inner.appendingPathComponent("t.yaml"),
                                 configDirectory: outer.url)
        c.start()
        defer { c.stop() }
        let ok = await waitUntil { c.store.lastError != nil }
        XCTAssertTrue(ok)
        XCTAssertTrue(c.store.lastError?.contains("outside the widget's folder") == true)
        XCTAssertEqual(outer.read("pwned"), "")
    }

    func testWidgetWithoutSourceDoesNothing() {
        let definition = WidgetDefinition(name: "t", layout: LayoutNode(.spacer(minLength: nil)))
        let c = WidgetController(definition: definition, widgetFile: URL(fileURLWithPath: "/tmp/t.yaml"),
                                 configDirectory: URL(fileURLWithPath: "/tmp"))
        c.start()
        XCTAssertFalse(c.isStarted)
    }

    func testStoreDoesNotRepublishUnchangedData() async throws {
        let store = WidgetStateStore()
        var changes = 0
        let cancellable = store.$data.dropFirst().sink { _ in changes += 1 }
        store.update(.object(["a": .number(1)]))
        store.update(.object(["a": .number(1)]))
        store.update(.object(["a": .number(2)]))
        XCTAssertEqual(changes, 2)
        cancellable.cancel()
    }
}
