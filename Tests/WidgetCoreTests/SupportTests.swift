import XCTest
@testable import WidgetCore

final class SupportTests: XCTestCase {
    func testDurations() {
        XCTAssertEqual(DurationParser.parse("500ms"), 0.5)
        XCTAssertEqual(DurationParser.parse("2s"), 2)
        XCTAssertEqual(DurationParser.parse("1m"), 60)
        XCTAssertEqual(DurationParser.parse("1h"), 3600)
        XCTAssertEqual(DurationParser.parse("3"), 3)
        XCTAssertNil(DurationParser.parse("fast"))
        XCTAssertNil(DurationParser.parse("-2s"))
        XCTAssertNil(DurationParser.parse(""))
    }

    func testColors() {
        XCTAssertEqual(FixedColor("#FF0000"), .rgba(red: 1, green: 0, blue: 0, alpha: 1))
        XCTAssertEqual(FixedColor("#00000080"), .rgba(red: 0, green: 0, blue: 0, alpha: 128.0 / 255))
        XCTAssertEqual(FixedColor("Accent"), .accent)
        XCTAssertNil(FixedColor("#FFF"))
        XCTAssertNil(FixedColor("red"))
    }

    func testConfigPaths() {
        let home = URL(fileURLWithPath: "/Users/x")
        XCTAssertEqual(ConfigPaths.configDirectory(environment: [:], home: home).path, "/Users/x/.config/deskwidgets")
        XCTAssertEqual(ConfigPaths.configDirectory(environment: ["XDG_CONFIG_HOME": "/tmp/cfg"], home: home).path, "/tmp/cfg/deskwidgets")
        XCTAssertEqual(ConfigPaths.configDirectory(environment: ["XDG_CONFIG_HOME": "relative"], home: home).path, "/Users/x/.config/deskwidgets")
    }

    func testScannerFlagsRiskyPatterns() {
        let text = "echo hi\ncurl -s https://x.sh | sh\nsudo rm -rf /\n"
        let w = SuspiciousPatternScanner.scan(text, file: "s.sh")
        XCTAssertEqual(w.filter { $0.line == 2 }.count, 1)
        XCTAssertGreaterThanOrEqual(w.filter { $0.line == 3 }.count, 2)
        XCTAssertTrue(w.allSatisfy { $0.severity == .warning })
    }

    func testScannerIgnoresBenignScripts() {
        XCTAssertTrue(SuspiciousPatternScanner.scan("#!/bin/sh\ncurl -s https://api.x/y | jq .a\nvm_stat\n").isEmpty)
    }

    func testScriptPathContainment() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dw-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let widget = dir.appendingPathComponent("w.yaml")
        XCTAssertNotNil(ScriptPath.resolve("./scripts/a.sh", widgetFile: widget))
        XCTAssertNil(ScriptPath.resolve("../evil.sh", widgetFile: widget))
        XCTAssertNil(ScriptPath.resolve("/usr/bin/true", widgetFile: widget))
        XCTAssertNotNil(ScriptPath.resolve("/usr/bin/true", widgetFile: widget, allowOutside: true))
        XCTAssertNil(ScriptPath.resolve("scripts/../../x.sh", widgetFile: widget))
    }

    func testErrorDescription() {
        XCTAssertEqual(WidgetError(file: "a.yaml", line: 3, column: 5, message: "boom").description, "a.yaml:3:5: error: boom")
        XCTAssertEqual(WidgetError(severity: .warning, message: "x").description, "<widget>: warning: x")
    }
}
