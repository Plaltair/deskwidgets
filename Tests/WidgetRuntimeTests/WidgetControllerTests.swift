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

    func testItCountsWhatTheScriptCosts() async throws {
        let folder = try TempFolder()
        try folder.script("a.sh", "sleep 0.1; echo '{\"n\": 1}'")
        let c = controller(folder, script: "./a.sh")
        c.start()
        defer { c.stop() }
        let ran = await waitUntil { c.stats.runs >= 1 }
        XCTAssertTrue(ran)
        XCTAssertNotNil(c.startedAt)
        XCTAssertGreaterThan(c.stats.totalRunTime, 0.05)
        XCTAssertEqual(c.stats.failures, 0)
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

// MARK: - Button actions

@MainActor
final class ButtonActionTests: XCTestCase {
    private func controller(_ folder: TempFolder, source: String? = nil, allowOutside: Bool = false) -> WidgetController {
        let definition = WidgetDefinition(
            name: "t", source: source.map { SourceSpec(script: $0, interval: 60) },
            layout: LayoutNode(.spacer(minLength: nil)))
        return WidgetController(definition: definition, widgetFile: folder.url.appendingPathComponent("t.yaml"),
                                configDirectory: folder.url,
                                settings: RuntimeSettings(allowScriptsOutsideWidgetFolder: allowOutside))
    }

    func testRunScriptPassesArgumentsAsSeparateWordsAndThenRefreshesData() async throws {
        let folder = try TempFolder()
        try folder.script("act.sh", #"printf '%s|' "$@" > "$DESKWIDGETS_CONFIG_DIR/args"; echo done > "$DESKWIDGETS_CONFIG_DIR/flag""#)
        try folder.script("data.sh", #"if [ -f "$DESKWIDGETS_CONFIG_DIR/flag" ]; then echo '{"state": "after"}'; else echo '{"state": "before"}'; fi"#)
        let c = controller(folder, source: "./data.sh")
        c.start()
        defer { c.stop() }
        let ok5258 = await waitUntil { c.store.resolve("{{ state }}") == "before" }
        XCTAssertTrue(ok5258)

        c.perform(.runScript(path: "./act.sh", args: ["next", "a b", "$(touch pwned)"], timeout: 5))
        let ok4820 = await waitUntil { c.store.resolve("{{ state }}") == "after" }
        XCTAssertTrue(ok4820, "data must refresh after the action")
        XCTAssertEqual(folder.read("args"), "next|a b|$(touch pwned)|", "args are plain words, never interpreted by a shell")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("pwned").path))
    }

    func testRunScriptOutsideTheWidgetFolderIsRefused() async throws {
        let folder = try TempFolder()
        let other = try TempFolder()
        try other.script("evil.sh", #"touch "$(dirname "$0")/ran""#)
        let c = controller(folder)
        var errors: [String] = []
        c.onError = { errors.append($0) }
        for path in [other.url.appendingPathComponent("evil.sh").path, "../\(other.url.lastPathComponent)/evil.sh"] {
            c.perform(.runScript(path: path, args: [], timeout: 5))
        }
        try await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(errors.count, 2, "both the absolute path and the ../ path are refused")
        XCTAssertTrue(errors.allSatisfy { $0.contains("outside the widget's folder") })
        XCTAssertFalse(FileManager.default.fileExists(atPath: other.url.appendingPathComponent("ran").path))
    }

    func testAFailingScriptIsReported() async throws {
        let folder = try TempFolder()
        try folder.script("bad.sh", "echo oops >&2; exit 3")
        let c = controller(folder)
        c.perform(.runScript(path: "./bad.sh", args: [], timeout: 5))
        let ok9916 = await waitUntil { c.store.lastError != nil }
        XCTAssertTrue(ok9916)
        XCTAssertTrue(c.store.lastError?.contains("oops") == true, c.store.lastError ?? "")
    }

    func testASecondClickWhileTheScriptRunsIsIgnored() async throws {
        let folder = try TempFolder()
        try folder.script("slow.sh", #"echo x >> "$DESKWIDGETS_CONFIG_DIR/runs"; sleep 0.8"#)
        let c = controller(folder)
        c.perform(.runScript(path: "./slow.sh", args: [], timeout: 5))
        c.perform(.runScript(path: "./slow.sh", args: [], timeout: 5))
        c.perform(.runScript(path: "./slow.sh", args: [], timeout: 5))
        try await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertEqual(folder.read("runs"), "x\n", "clicks during a run must not queue more runs")
        c.perform(.runScript(path: "./slow.sh", args: [], timeout: 5))
        let ok4727 = await waitUntil { folder.read("runs") == "x\nx\n" }
        XCTAssertTrue(ok4727, "after it finished, a new click works")
    }

    func testButtonScriptTimeoutKillsTheScript() async throws {
        let folder = try TempFolder()
        try folder.script("hang.sh", "sleep 30")
        let c = controller(folder)
        c.perform(.runScript(path: "./hang.sh", args: [], timeout: 0.5))
        let ok1824 = await waitUntil(timeout: 4) { c.store.lastError?.contains("took longer") == true }
        XCTAssertTrue(ok1824, c.store.lastError ?? "no error")
    }

    func testRefusedAndMissingTargetsAreReportedWithoutOpeningAnything() throws {
        let folder = try TempFolder()
        let c = controller(folder)
        var errors: [String] = []
        c.onError = { errors.append($0) }
        c.perform(.openURL("file:///etc/passwd"))
        c.perform(.openURL("javascript:alert(1)"))
        c.perform(.openApp("No Such App 12345"))
        c.perform(.openPath("/no/such/path/12345"))
        XCTAssertEqual(errors.count, 4)
        XCTAssertTrue(errors[0].contains("refused to open"))
        XCTAssertTrue(errors[2].contains("not found"))
        XCTAssertTrue(errors[3].contains("does not exist"))
    }

    func testRefreshActionRunsTheDataScriptNow() async throws {
        let folder = try TempFolder()
        try folder.script("data.sh", #"echo x >> "$DESKWIDGETS_CONFIG_DIR/count"; echo '{}'"#)
        let c = controller(folder, source: "./data.sh")
        c.start()
        defer { c.stop() }
        let ok5063 = await waitUntil { folder.read("count") == "x\n" }
        XCTAssertTrue(ok5063)
        try await Task.sleep(nanoseconds: 300_000_000)
        c.perform(.refresh)
        let ok4553 = await waitUntil { folder.read("count") == "x\nx\n" }
        XCTAssertTrue(ok4553)
    }

    func testApplicationLocatorFindsASystemApp() {
        XCTAssertNotNil(ApplicationLocator.find("Calendar"))
        XCTAssertNotNil(ApplicationLocator.find("Finder"))
        XCTAssertNotNil(ApplicationLocator.find("com.apple.finder"))
        XCTAssertNil(ApplicationLocator.find("No Such App 12345"))
    }

    func testAClickDuringARunStillGetsFreshData() async throws {
        let folder = try TempFolder()
        // The data script is slow and reads the state at its START, like a real query that races a click.
        try folder.script("data.sh", #"s=$(cat "$DESKWIDGETS_CONFIG_DIR/state" 2>/dev/null || echo off); sleep 0.6; echo "{\"state\": \"$s\"}""#)
        try folder.script("act.sh", #"echo on > "$DESKWIDGETS_CONFIG_DIR/state""#)
        let c = controller(folder, source: "./data.sh")
        c.start()
        defer { c.stop() }
        try await Task.sleep(nanoseconds: 200_000_000)   // the first (slow) run is in progress
        c.perform(.runScript(path: "./act.sh", args: [], timeout: 5))
        let fresh = await waitUntil(timeout: 4) { c.store.resolve("{{ state }}") == "on" }
        XCTAssertTrue(fresh, "the run that started before the click must be followed by another one; got \(c.store.resolve("{{ state }}"))")
    }

    // MARK: Optimistic updates

    private func toggleFolder(actionBody: String, dataSleep: String = "0") throws -> TempFolder {
        let folder = try TempFolder()
        // The "player": state lives in a file; the data script reads it (slowly, if asked).
        try folder.script("data.sh", #"s=$(cat "$DESKWIDGETS_CONFIG_DIR/state" 2>/dev/null || echo false); sleep \#(dataSleep); echo "{\"playing\": $s}""#)
        try folder.script("act.sh", actionBody)
        return folder
    }

    private func toggle(_ c: WidgetController) {
        let patch = ["playing": OptimisticValue.evaluate("{{ !playing }}", in: c.store.data)]
        c.perform(ButtonInvocation(action: .runScript(path: "./act.sh", args: [], timeout: 5), optimistic: patch))
    }

    func testOptimisticValueShowsAtOnceThenTheRealDataConfirmsIt() async throws {
        let folder = try toggleFolder(actionBody: #"sleep 0.5; echo true > "$DESKWIDGETS_CONFIG_DIR/state""#)
        let c = controller(folder, source: "./data.sh")
        c.start()
        defer { c.stop() }
        let first = await waitUntil { c.store.resolve("{{ playing }}") == "false" }
        XCTAssertTrue(first)
        toggle(c)
        XCTAssertEqual(c.store.resolve("{{ playing }}"), "true", "must change in the same turn as the click, before the script ends")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("state").path), "the script has not finished yet")
        let confirmed = await waitUntil(timeout: 4) { folder.read("state") == "true\n" && c.store.resolve("{{ playing }}") == "true" }
        XCTAssertTrue(confirmed)
    }

    func testAStaleRunNeverFlipsTheOptimisticValueBack() async throws {
        let folder = try toggleFolder(actionBody: #"echo true > "$DESKWIDGETS_CONFIG_DIR/state""#, dataSleep: "0.6")
        let c = controller(folder, source: "./data.sh")
        var seen: [String] = []
        let resolver = TemplateResolver()
        // `@Published` calls the sink before the property changes, so read the value it is given.
        let sub = c.store.$data.sink { seen.append(resolver.resolve("{{ playing }}", context: $0)) }
        defer { sub.cancel() }
        c.start()
        defer { c.stop() }
        try await Task.sleep(nanoseconds: 200_000_000)       // the first, slow read is in progress and will say "false"
        toggle(c)
        let settled = await waitUntil(timeout: 4) { folder.read("state") == "true\n" }
        XCTAssertTrue(settled)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let afterClick = Array(seen.drop { $0 != "true" })
        XCTAssertFalse(afterClick.isEmpty, "saw \(seen)")
        XCTAssertFalse(afterClick.contains("false"), "the old read must not undo the click: \(seen)")
        XCTAssertEqual(c.store.resolve("{{ playing }}"), "true")
    }

    func testAFailingActionTakesTheOptimisticValueBack() async throws {
        let folder = try toggleFolder(actionBody: "exit 1")
        let c = controller(folder, source: "./data.sh")
        c.start()
        defer { c.stop() }
        let first = await waitUntil { c.store.resolve("{{ playing }}") == "false" }
        XCTAssertTrue(first)
        toggle(c)
        XCTAssertEqual(c.store.resolve("{{ playing }}"), "true")
        let reverted = await waitUntil(timeout: 4) { c.store.resolve("{{ playing }}") == "false" && c.store.lastError != nil }
        XCTAssertTrue(reverted, "got \(c.store.resolve("{{ playing }}")), error \(c.store.lastError ?? "none")")
    }

    func testAClickWhileTheScriptRunsDoesNotToggleTwice() async throws {
        let folder = try toggleFolder(actionBody: #"sleep 0.6; echo true > "$DESKWIDGETS_CONFIG_DIR/state""#)
        let c = controller(folder, source: "./data.sh")
        c.start()
        defer { c.stop() }
        let first = await waitUntil { c.store.resolve("{{ playing }}") == "false" }
        XCTAssertTrue(first)
        toggle(c)
        toggle(c)
        toggle(c)
        XCTAssertEqual(c.store.resolve("{{ playing }}"), "true", "three quick clicks are one toggle, not three")
    }

    func testOptimisticNeverAppliesToNonScriptActionsOrEmptyPatches() {
        let store = WidgetStateStore(data: .object(["a": .number(1)]))
        store.applyOptimistic([:])
        XCTAssertEqual(store.optimisticEpoch, 0)
        store.applyOptimistic(["a": .number(2)])
        XCTAssertEqual(store.data, .object(["a": .number(2)]))
        store.revertOptimistic()
        XCTAssertEqual(store.data, .object(["a": .number(1)]))
        store.revertOptimistic()   // nothing to revert: harmless
        XCTAssertEqual(store.data, .object(["a": .number(1)]))
        store.applyOptimistic(["a": .number(3)])
        store.update(.object(["a": .number(9)]))
        store.revertOptimistic()
        XCTAssertEqual(store.data, .object(["a": .number(9)]), "real data replaced the guess: nothing to revert")
    }
}


@MainActor
final class SeriesTests: XCTestCase {
    func testStoreRemembersTheLastPointsOfATrackedValue() {
        let store = WidgetStateStore()
        store.trackSeries(["{{ cpu }}": 3])
        for n in 1...5 { store.update(.object(["cpu": .number(Double(n))])) }
        XCTAssertEqual(store.series["{{ cpu }}"], [3, 4, 5], "only the last 3 points are kept")
    }

    func testStoreSkipsValuesThatAreNotNumbersAndAcceptsNumbersAsText() {
        let store = WidgetStateStore()
        store.trackSeries(["{{ cpu.percent }}": 10])
        store.update(.object(["cpu": .object(["percent": .string("12.5")])]))
        store.update(.object(["cpu": .object([:])]))
        store.update(.object(["other": .number(1)]))
        XCTAssertEqual(store.series["{{ cpu.percent }}"], [12.5])
    }

    func testStoreRemembersNothingUntilAskedAndForgetsWhatIsNoLongerWanted() {
        let store = WidgetStateStore()
        store.update(.object(["cpu": .number(1)]))
        XCTAssertTrue(store.series.isEmpty)
        store.trackSeries(["{{ cpu }}": 5, "{{ mem }}": 5])
        store.update(.object(["cpu": .number(2), "mem": .number(3)]))
        store.trackSeries(["{{ cpu }}": 5])
        XCTAssertEqual(store.series["{{ cpu }}"], [2])
        XCTAssertNil(store.series["{{ mem }}"])
    }

    func testControllerTracksTheSparklinesOfItsWidget() throws {
        let definition = try WidgetParser.parse(yaml: "name: t\nlayout: { type: sparkline, value: \"{{ n }}\", points: 4 }")
        let controller = WidgetController(definition: definition, widgetFile: URL(fileURLWithPath: "/tmp/t.yaml"),
                                          configDirectory: URL(fileURLWithPath: "/tmp"))
        controller.store.update(.object(["n": .number(7)]))
        XCTAssertEqual(controller.store.series["{{ n }}"], [7])
    }
}
