import AppKit
import WidgetCore
import XCTest
@testable import WidgetRuntime

@MainActor
final class SourceEventRuntimeTests: XCTestCase {
    /// A widget whose interval is too long to matter, so every run after the first comes from an event.
    private func controller(_ folder: TempFolder, on: [SourceEvent], spacing: TimeInterval = 0,
                            interval: TimeInterval = 3600) throws -> WidgetController {
        try folder.script("count.sh", #"echo x >> runs; echo '{"n": 1}'"#)
        let definition = WidgetDefinition(
            name: "t", source: SourceSpec(script: "./count.sh", interval: interval, format: .json, on: on),
            layout: LayoutNode(.spacer(minLength: nil)))
        return WidgetController(definition: definition, widgetFile: folder.url.appendingPathComponent("t.yaml"),
                                configDirectory: folder.url, settings: RuntimeSettings(eventSpacing: spacing))
    }

    private func runs(_ folder: TempFolder) -> Int { folder.read("runs").split(separator: "\n").count }

    private func write(_ text: String, to name: String, in folder: TempFolder) throws {
        try text.write(to: folder.url.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    /// Starts the widget and waits for the first read and for the watching to be in place.
    private func start(_ c: WidgetController, _ folder: TempFolder) async throws {
        c.start()
        let ran = await waitUntil { self.runs(folder) == 1 }
        XCTAssertTrue(ran)
        try await pause(0.5)
    }

    func testAChangedFileRunsTheScript() async throws {
        let folder = try TempFolder()
        // The file does not exist yet: creating it counts too.
        let c = try controller(folder, on: [.file("data.txt")])
        defer { c.stop() }
        try await start(c, folder)
        try write("one", to: "data.txt", in: folder)
        let ran = await waitUntil(timeout: 6) { self.runs(folder) == 2 }
        XCTAssertTrue(ran)
    }

    func testOtherFilesDoNothing() async throws {
        let folder = try TempFolder()
        let c = try controller(folder, on: [.file("data.txt")])
        defer { c.stop() }
        try await start(c, folder)
        try write("one", to: "other.txt", in: folder)
        try await pause(1.2)
        XCTAssertEqual(runs(folder), 1)
    }

    func testAFolderCountsWhatIsInIt() async throws {
        let folder = try TempFolder()
        let inbox = folder.url.appendingPathComponent("inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        // macOS would report a folder made a moment ago as a change to it.
        try await pause(1)
        let c = try controller(folder, on: [.file("inbox")])
        defer { c.stop() }
        try await start(c, folder)
        try write("one", to: "inbox/a.txt", in: folder)
        let ran = await waitUntil(timeout: 6) { self.runs(folder) == 2 }
        XCTAssertTrue(ran)
    }

    func testANewDayRunsTheScript() async throws {
        let folder = try TempFolder()
        let c = try controller(folder, on: [.day])
        defer { c.stop() }
        try await start(c, folder)
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        let ran = await waitUntil(timeout: 6) { self.runs(folder) == 2 }
        XCTAssertTrue(ran)
        XCTAssertEqual(c.stats.eventRuns, 1)
    }

    private func assertRuns(on event: SourceEvent, after post: () -> Void,
                            file: StaticString = #filePath, line: UInt = #line) async throws {
        let folder = try TempFolder()
        let c = try controller(folder, on: [event])
        defer { c.stop() }
        try await start(c, folder)
        post()
        let ran = await waitUntil(timeout: 6) { c.stats.eventRuns > 0 && self.runs(folder) >= 2 }
        XCTAssertTrue(ran, file: file, line: line)
    }

    func testMacNotificationsRunTheScript() async throws {
        let workspace = NSWorkspace.shared.notificationCenter
        try await assertRuns(on: .volumes) { workspace.post(name: NSWorkspace.didMountNotification, object: nil) }
        try await assertRuns(on: .apps) {
            workspace.post(name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        }
        try await assertRuns(on: .displays) {
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        }
    }

    func testAnotherAppearanceRunsTheScript() async throws {
        let app = NSApplication.shared
        app.appearance = NSAppearance(named: .aqua)
        defer { app.appearance = nil }
        try await assertRuns(on: .appearance) { app.appearance = NSAppearance(named: .darkAqua) }
    }

    func testEventsCloseTogetherAreOneLaterRun() async throws {
        let folder = try TempFolder()
        let c = try controller(folder, on: [.day], spacing: 1)
        defer { c.stop() }
        try await start(c, folder)
        for _ in 1...5 { NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil) }
        try await pause(2.5)
        XCTAssertEqual(runs(folder), 3, "one at once, then one for all the others")
    }

    func testWithoutATimerOnlyEventsRunTheScriptAgain() async throws {
        let folder = try TempFolder()
        let c = try controller(folder, on: [.day], interval: SourceSpec.never)
        defer { c.stop() }
        try await start(c, folder)
        XCTAssertTrue(c.isStarted)
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        let ran = await waitUntil(timeout: 6) { self.runs(folder) == 2 }
        XCTAssertTrue(ran)
    }

    func testAStoppedWidgetIgnoresEvents() async throws {
        let folder = try TempFolder()
        let c = try controller(folder, on: [.day, .file("data.txt"), .power])
        try await start(c, folder)
        c.stop()
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        try write("one", to: "data.txt", in: folder)
        try await pause(1.2)
        XCTAssertEqual(runs(folder), 1)
    }
}
