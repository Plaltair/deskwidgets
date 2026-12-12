import XCTest
@testable import WidgetCore

final class ConsoleTests: XCTestCase {
    private func parse(_ console: String, extra: String = "") throws -> WidgetDefinition {
        try WidgetParser.parse(yaml: """
        name: c
        \(extra)
        layout:
          type: vstack
          children:
            - \(console)
        """)
    }

    func testAConsoleIsReadAndWrittenBack() throws {
        let widget = try parse("{ type: console, path: ~/Projects, rows: 20, size: 11, timeout: 5m }")
        XCTAssertEqual(widget.layout.consoles, [ConsoleSpec(path: "~/Projects", rows: 20, size: 11, timeout: 300)])
        XCTAssertTrue(widget.layout.isInteractive)
        let again = try WidgetParser.parse(yaml: WidgetWriter.yaml(for: widget))
        XCTAssertEqual(again.layout.consoles, widget.layout.consoles)
    }

    func testDefaults() throws {
        XCTAssertEqual(try parse("{ type: console }").layout.consoles, [ConsoleSpec()])
    }

    /// A widget from someone else must not be able to decide what runs.
    func testAWidgetFileCannotGiveACommand() {
        for key in ["command", "run", "script", "args", "value", "submit"] {
            XCTAssertThrowsError(try parse("{ type: console, \(key): ls }"), key)
        }
    }

    func testWrongValuesAreRefused() {
        XCTAssertThrowsError(try parse("{ type: console, path: \"{{ folder }}\" }"))
        XCTAssertThrowsError(try parse("{ type: console, rows: 2 }"))
        XCTAssertThrowsError(try parse("{ type: console, rows: 61 }"))
        XCTAssertThrowsError(try parse("{ type: console, timeout: 0 }"))
        XCTAssertThrowsError(try parse("{ type: console }", extra: "click_through: true"))
    }
}
