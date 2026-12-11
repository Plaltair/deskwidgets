import XCTest
@testable import WidgetCore

final class GlobalConfigTests: XCTestCase {
    func testDefaultsForEmptyFile() throws {
        XCTAssertEqual(try GlobalConfigParser.parse(yaml: ""), GlobalConfig())
        XCTAssertEqual(try GlobalConfigParser.parse(yaml: "# nothing\n"), GlobalConfig())
    }

    func testAllKeys() throws {
        let c = try GlobalConfigParser.parse(yaml: """
        refresh_floor: 2s
        allow_scripts_outside_widget_folder: true
        battery_interval_multiplier: 3
        """)
        XCTAssertEqual(c, GlobalConfig(refreshFloor: 2, allowScriptsOutsideWidgetFolder: true, batteryIntervalMultiplier: 3))
    }

    func testThemeAccentAndFont() throws {
        let c = try GlobalConfigParser.parse(yaml: """
        theme: dark
        accent: "#FF8800"
        font: { design: rounded, scale: 1.25 }
        """)
        XCTAssertEqual(c.theme, .dark)
        XCTAssertEqual(c.accent, FixedColor("#FF8800"))
        XCTAssertEqual(c.fontDesign, .rounded)
        XCTAssertEqual(c.fontScale, 1.25)
        XCTAssertEqual(try GlobalConfigParser.parse(yaml: "").theme, .system)
    }

    func testThemeErrors() {
        func failure(_ yaml: String) -> String? {
            do { _ = try GlobalConfigParser.parse(yaml: yaml); return nil } catch { return (error as? WidgetError)?.message }
        }
        XCTAssertTrue(failure("theme: sepia")?.contains("invalid theme") == true)
        XCTAssertTrue(failure("accent: accent")?.contains("invalid accent") == true)
        XCTAssertTrue(failure("accent: \"{{ x }}\"")?.contains("invalid accent") == true)
        XCTAssertNotNil(failure("font: { scale: 9 }"))
        XCTAssertNotNil(failure("font: { design: comic }"))
        XCTAssertNotNil(failure("font: { size: 3 }"))
    }

    func testErrorsCarryLines() {
        func failure(_ yaml: String) -> WidgetError? {
            do { _ = try GlobalConfigParser.parse(yaml: yaml, file: "config.yaml"); return nil } catch { return error as? WidgetError }
        }
        let unknown = failure("refresh_floor: 1s\ncolour: dark")
        XCTAssertEqual(unknown?.line, 2)
        XCTAssertTrue(unknown?.message.contains("unknown key 'colour'") == true)
        XCTAssertEqual(failure("refresh_floor: 100ms")?.message, "refresh_floor must be at least 500ms")
        XCTAssertNotNil(failure("battery_interval_multiplier: 0"))
        XCTAssertNotNil(failure("max_concurrent_scripts: 0"))
        XCTAssertEqual(GlobalConfig().maxConcurrentScripts, 3)
        XCTAssertEqual(try GlobalConfigParser.parse(yaml: "max_concurrent_scripts: 6\n").maxConcurrentScripts, 6)
        XCTAssertNotNil(failure("allow_scripts_outside_widget_folder: maybe"))
        XCTAssertNotNil(failure("[1, 2]"))
        XCTAssertTrue(failure("a: [unclosed")?.message.hasPrefix("invalid YAML") == true)
    }

    func testParseFileMissing() {
        XCTAssertThrowsError(try GlobalConfigParser.parse(file: URL(fileURLWithPath: "/nonexistent/config.yaml")))
    }
}

final class ScaffoldTests: XCTestCase {
    private func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dw-sc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    func testCreatesValidExecutableWidget() throws {
        let dir = try tempDir()
        let created = try Scaffold.create(name: "clock", in: dir)
        let definition = try WidgetParser.parse(file: created.widget)
        XCTAssertEqual(definition.name, "clock")
        XCTAssertEqual(definition.source?.script, "./scripts/clock.sh")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: created.script.path))
        let resolved = ScriptPath.resolve(definition.source!.script, widgetFile: created.widget)
        XCTAssertEqual(resolved?.resolvingSymlinksInPath().path, created.script.resolvingSymlinksInPath().path)
    }

    func testNeverOverwritesAndValidatesName() throws {
        let dir = try tempDir()
        try Scaffold.create(name: "a", in: dir)
        XCTAssertThrowsError(try Scaffold.create(name: "a", in: dir)) {
            guard case .alreadyExists = $0 as? ScaffoldError else { return XCTFail("\($0)") }
        }
        XCTAssertThrowsError(try Scaffold.create(name: "bad name", in: dir)) {
            XCTAssertEqual($0 as? ScaffoldError, .invalidName("bad name"))
        }
        XCTAssertThrowsError(try Scaffold.create(name: "", in: dir))
    }

    func testFreeName() throws {
        let dir = try tempDir()
        XCTAssertEqual(Scaffold.freeName(base: "example", in: dir), "example")
        try Scaffold.create(name: "example", in: dir)
        XCTAssertEqual(Scaffold.freeName(base: "example", in: dir), "example2")
        try Scaffold.create(name: "example2", in: dir)
        XCTAssertEqual(Scaffold.freeName(base: "example", in: dir), "example3")
    }
}
