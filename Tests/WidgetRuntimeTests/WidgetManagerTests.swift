import WidgetCore
import XCTest
@testable import WidgetRuntime

@MainActor
private final class RecordingDelegate: WidgetManagerDelegate {
    var shown: [String] = []
    var hidden: [String] = []
    var updates = 0
    func widgetManager(_ manager: WidgetManager, show widget: LoadedWidget) { shown.append(widget.name) }
    func widgetManager(_ manager: WidgetManager, hideWidgetNamed name: String) { hidden.append(name) }
    func widgetManagerDidUpdate(_ manager: WidgetManager) { updates += 1 }
}

@MainActor
final class WidgetManagerTests: XCTestCase {
    private var root: URL!
    private var widgets: URL { root.appendingPathComponent("widgets") }
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("dw-mgr-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("widgets/scripts"), withIntermediateDirectories: true)
        let suite = "dw-test-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        addTeardownBlock { [root] in
            UserDefaults().removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root!)
        }
    }

    private func yaml(_ name: String, text: String = "hi", extra: String = "") -> String {
        "name: \(name)\n\(extra)layout: { type: text, value: \"\(text)\" }\n"
    }

    private func write(_ file: String, _ content: String) throws {
        try content.write(to: widgets.appendingPathComponent(file), atomically: true, encoding: .utf8)
    }

    private func makeManager() -> (WidgetManager, RecordingDelegate) {
        let manager = WidgetManager(configDirectory: root, defaults: defaults)
        let delegate = RecordingDelegate()
        manager.delegate = delegate
        return (manager, delegate)
    }

    func testDeletingAWidgetTrashesOnlyItsFileAndForgetsItWasOff() throws {
        try write("a.yaml", yaml("alpha"))
        try write("b.yaml", yaml("beta"))
        try write("scripts/shared.sh", "#!/bin/sh\n")
        let (m, d) = makeManager()
        m.reload()
        m.setEnabled(false, widgetNamed: "alpha")
        var trashed: [String] = []
        try m.delete(widgetNamed: "alpha") {
            trashed.append($0.lastPathComponent)
            try FileManager.default.removeItem(at: $0)
        }
        XCTAssertEqual(trashed, ["a.yaml"])
        XCTAssertEqual(m.widgets.map(\.name), ["beta"])
        XCTAssertTrue(d.hidden.contains("alpha"))
        XCTAssertTrue(m.isEnabled("alpha"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: widgets.appendingPathComponent("scripts/shared.sh").path))
        m.stop()
    }

    func testAWidgetThatCannotBeTrashedStays() throws {
        try write("a.yaml", yaml("alpha"))
        let (m, _) = makeManager()
        m.reload()
        XCTAssertThrowsError(try m.delete(widgetNamed: "alpha") { _ in throw CocoaError(.fileWriteNoPermission) })
        XCTAssertEqual(m.widgets.map(\.name), ["alpha"])
        m.stop()
    }

    func testLoadsValidWidgetsAndReportsInvalidOnes() throws {
        try write("a.yaml", yaml("alpha"))
        try write("b.yml", yaml("beta"))
        try write("broken.yaml", "name: x\nlayout:\n  type: carousel\n")
        try write("notes.txt", "ignored")
        let (m, d) = makeManager()
        m.reload()
        XCTAssertEqual(m.widgets.map(\.name), ["alpha", "beta"])
        XCTAssertEqual(Set(d.shown), ["alpha", "beta"])
        XCTAssertEqual(m.issues.count, 1)
        XCTAssertEqual(m.issues.first?.line, 3)
        XCTAssertTrue(m.issues.first?.text.hasPrefix("broken.yaml:3:") == true)
        XCTAssertEqual(m.issues.first?.file.lastPathComponent, "broken.yaml")
        m.stop()
    }

    func testEditingAppliesAndUnchangedFilesDoNotRestart() throws {
        try write("a.yaml", yaml("alpha", text: "one"))
        let (m, d) = makeManager()
        m.reload()
        XCTAssertEqual(d.shown, ["alpha"])
        m.reload()
        XCTAssertEqual(d.shown, ["alpha"], "an unchanged file must not be shown again")
        try write("a.yaml", yaml("alpha", text: "two"))
        m.reload()
        XCTAssertEqual(d.shown, ["alpha", "alpha"])
        guard case .text(let t) = m.widgets[0].definition.layout.kind else { return XCTFail() }
        XCTAssertEqual(t.value, "two")
        m.stop()
    }

    func testLastValidVersionSurvivesAnError() throws {
        try write("a.yaml", yaml("alpha", text: "good"))
        let (m, d) = makeManager()
        m.reload()
        try write("a.yaml", "name: alpha\nlayout:\n  type: text\n  value: ok\n  bogus: 1\n")
        m.reload()
        XCTAssertEqual(m.widgets.map(\.name), ["alpha"], "the widget must keep running")
        guard case .text(let t) = m.widgets[0].definition.layout.kind else { return XCTFail() }
        XCTAssertEqual(t.value, "good")
        XCTAssertEqual(d.hidden, [], "no window may be closed because of a typo")
        XCTAssertEqual(m.issues.count, 1)
        XCTAssertEqual(m.issues[0].line, 5)
        // fixing the file clears the issue and applies the change
        try write("a.yaml", yaml("alpha", text: "fixed"))
        m.reload()
        XCTAssertTrue(m.issues.isEmpty)
        guard case .text(let t2) = m.widgets[0].definition.layout.kind else { return XCTFail() }
        XCTAssertEqual(t2.value, "fixed")
        m.stop()
    }

    func testDeletedFileRemovesWidget() throws {
        try write("a.yaml", yaml("alpha"))
        let (m, d) = makeManager()
        m.reload()
        try FileManager.default.removeItem(at: widgets.appendingPathComponent("a.yaml"))
        m.reload()
        XCTAssertTrue(m.widgets.isEmpty)
        XCTAssertEqual(d.hidden, ["alpha"])
    }

    func testRenamingAWidgetHidesTheOldName() throws {
        try write("a.yaml", yaml("alpha"))
        let (m, d) = makeManager()
        m.reload()
        try write("a.yaml", yaml("gamma"))
        m.reload()
        XCTAssertEqual(m.widgets.map(\.name), ["gamma"])
        XCTAssertEqual(d.hidden, ["alpha"])
        XCTAssertEqual(d.shown, ["alpha", "gamma"])
        m.stop()
    }

    func testDuplicateNamesAreReported() throws {
        try write("a.yaml", yaml("same"))
        try write("b.yaml", yaml("same"))
        let (m, _) = makeManager()
        m.reload()
        XCTAssertEqual(m.widgets.count, 1)
        XCTAssertTrue(m.issues.first?.text.contains("duplicate widget name 'same'") == true)
        XCTAssertEqual(m.issues.first?.file.lastPathComponent, "b.yaml")
        m.stop()
    }

    func testPlacementWarningsAreListedAndClear() throws {
        try write("a.yaml", yaml("alpha"))
        let (m, d) = makeManager()
        m.reload()
        XCTAssertTrue(m.issues.isEmpty)
        let updates = d.updates

        m.setPlacementWarning("alpha: the widget is outside the screen", forWidgetNamed: "alpha")
        XCTAssertEqual(m.issues.map(\.kind), [.placement])
        XCTAssertEqual(m.issues.first?.file.lastPathComponent, "a.yaml", "clicking it opens the widget file")
        XCTAssertEqual(d.updates, updates + 1)

        m.setPlacementWarning("alpha: the widget is outside the screen", forWidgetNamed: "alpha")
        XCTAssertEqual(d.updates, updates + 1, "an unchanged warning must not refresh the menu again")

        m.setEnabled(false, widgetNamed: "alpha")
        XCTAssertTrue(m.issues.isEmpty, "a disabled widget has nothing to warn about")
        m.setEnabled(true, widgetNamed: "alpha")
        XCTAssertEqual(m.issues.count, 1)

        m.setPlacementWarning(nil, forWidgetNamed: "alpha")
        XCTAssertTrue(m.issues.isEmpty)
        m.stop()
    }

    func testDisablingHidesAndIsRemembered() throws {
        try write("a.yaml", yaml("alpha"))
        let (m, d) = makeManager()
        m.reload()
        m.setEnabled(false, widgetNamed: "alpha")
        XCTAssertEqual(d.hidden, ["alpha"])
        XCTAssertFalse(m.widgets[0].isEnabled)
        XCTAssertFalse(m.widgets[0].controller.isStarted)
        m.setEnabled(true, widgetNamed: "alpha")
        XCTAssertEqual(d.shown, ["alpha", "alpha"])
        m.setEnabled(false, widgetNamed: "alpha")
        m.stop()

        // a new manager (like after relaunching the app) keeps it disabled
        let (m2, d2) = makeManager()
        m2.reload()
        XCTAssertFalse(m2.isEnabled("alpha"))
        XCTAssertEqual(d2.shown, [], "a disabled widget must not be shown")
        XCTAssertEqual(m2.widgets.map(\.isEnabled), [false])
        m2.stop()
    }

    /// What installing a package relies on: turned off before its file exists, a widget never starts.
    func testAWidgetTurnedOffBeforeItsFileExistsNeverStarts() throws {
        let (manager, delegate) = makeManager()
        manager.start()
        defer { manager.stop() }
        manager.setEnabled(false, widgetNamed: "later")
        try write("later.yaml", yaml("later"))
        manager.reload()
        let widget = try XCTUnwrap(manager.widgets.first { $0.name == "later" })
        XCTAssertFalse(widget.isEnabled)
        XCTAssertFalse(widget.controller.isStarted)
        XCTAssertFalse(delegate.shown.contains("later"))
    }

    func testAWidgetTurnedOffByAnotherProcessWhileRunningNeverStarts() throws {
        let (manager, delegate) = makeManager()
        manager.start()
        defer { manager.stop() }
        WidgetManager.turnOff("later", in: defaults)
        try write("later.yaml", yaml("later"))
        manager.reload()
        XCTAssertFalse(manager.isEnabled("later"))
        XCTAssertFalse(delegate.shown.contains("later"))
    }

    func testAWidgetWithAFolderOfItsOwnIsLoadedAndTrashedWhole() throws {
        let (manager, _) = makeManager()
        manager.start()
        defer { manager.stop() }
        try FileManager.default.createDirectory(at: widgets.appendingPathComponent("own/scripts"), withIntermediateDirectories: true)
        try write("own/widget.yaml", yaml("own"))
        try write("single.yaml", yaml("single"))
        manager.reload()
        XCTAssertEqual(manager.widgets.map(\.name), ["own", "single"])

        var trashed: [String] = []
        try manager.delete(widgetNamed: "own") { trashed.append($0.lastPathComponent); try FileManager.default.removeItem(at: $0) }
        try manager.delete(widgetNamed: "single") { trashed.append($0.lastPathComponent); try FileManager.default.removeItem(at: $0) }
        XCTAssertEqual(trashed, ["own", "single.yaml"])
        XCTAssertTrue(manager.widgets.isEmpty)
    }

    func testScriptErrorsAreListedAndClear() async throws {
        let script = widgets.appendingPathComponent("scripts/s.sh")
        try "#!/bin/sh\nexit 4\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try write("a.yaml", yaml("alpha", extra: "source: { script: ./scripts/s.sh, interval: 500ms }\n"))
        let (m, _) = makeManager()
        m.reload()
        let sawError = await waitUntil { m.issues.contains { $0.kind == .script } }
        XCTAssertTrue(sawError)
        XCTAssertTrue(m.issues.first { $0.kind == .script }?.text.contains("alpha: the script exited with status 4") == true)

        try "#!/bin/sh\necho '{}'\n".write(to: script, atomically: true, encoding: .utf8)
        let cleared = await waitUntil(timeout: 6) { m.issues.isEmpty }
        XCTAssertTrue(cleared)
        m.stop()
    }

    func testGlobalConfigErrorKeepsLastValidSettings() throws {
        try write("a.yaml", yaml("alpha"))
        try "refresh_floor: 3s\n".write(to: root.appendingPathComponent("config.yaml"), atomically: true, encoding: .utf8)
        let (m, _) = makeManager()
        m.reload()
        XCTAssertEqual(m.globalConfig.refreshFloor, 3)
        try "refresh_floor: nope\n".write(to: root.appendingPathComponent("config.yaml"), atomically: true, encoding: .utf8)
        m.reload()
        XCTAssertEqual(m.globalConfig.refreshFloor, 3, "invalid config keeps the last valid settings")
        XCTAssertEqual(m.issues.first?.file.lastPathComponent, "config.yaml")
        XCTAssertEqual(m.widgets.count, 1)
        try FileManager.default.removeItem(at: root.appendingPathComponent("config.yaml"))
        m.reload()
        XCTAssertEqual(m.globalConfig, GlobalConfig())
        XCTAssertTrue(m.issues.isEmpty)
        m.stop()
    }

    func testChangedGlobalConfigRestartsWidgets() throws {
        try write("a.yaml", yaml("alpha"))
        let (m, d) = makeManager()
        m.reload()
        try "battery_interval_multiplier: 2\n".write(to: root.appendingPathComponent("config.yaml"), atomically: true, encoding: .utf8)
        m.reload()
        XCTAssertEqual(d.shown, ["alpha", "alpha"])
        m.stop()
    }

    func testOnlyFileMode() throws {
        try write("a.yaml", yaml("alpha"))
        try write("b.yaml", yaml("beta"))
        let manager = WidgetManager(configDirectory: root, onlyFile: widgets.appendingPathComponent("b.yaml"), defaults: defaults)
        manager.reload()
        XCTAssertEqual(manager.widgets.map(\.name), ["beta"])
        manager.stop()
    }

    // MARK: Real file watching

    func testHotReloadFromFileSystemEvents() async throws {
        try write("a.yaml", yaml("alpha", text: "before"))
        let (m, d) = makeManager()
        m.start()
        defer { m.stop() }
        XCTAssertEqual(d.shown, ["alpha"])
        try await Task.sleep(nanoseconds: 600_000_000)  // let the event stream settle

        try write("a.yaml", yaml("alpha", text: "after"))
        let edited = await waitUntil(timeout: 8) {
            if case .text(let t)? = m.widgets.first?.definition.layout.kind { return t.value == "after" }
            return false
        }
        XCTAssertTrue(edited, "an edit must be picked up without a manual reload")

        try write("b.yaml", yaml("beta"))
        let added = await waitUntil(timeout: 8) { m.widgets.map(\.name) == ["alpha", "beta"] }
        XCTAssertTrue(added, "a new file must appear")

        try write("b.yaml", "name: beta\nlayout: { type: nope }\n")
        let flagged = await waitUntil(timeout: 8) { m.issues.count == 1 }
        XCTAssertTrue(flagged)
        XCTAssertEqual(m.widgets.map(\.name), ["alpha", "beta"], "last valid beta must keep running")

        try FileManager.default.removeItem(at: widgets.appendingPathComponent("b.yaml"))
        let removed = await waitUntil(timeout: 8) { m.widgets.map(\.name) == ["alpha"] && m.issues.isEmpty }
        XCTAssertTrue(removed)
    }
}
