import XCTest
@testable import WidgetCore

final class FieldTests: XCTestCase {
    private static let examples = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Examples/widgets")

    private func parse(_ field: String, extra: String = "") throws -> WidgetDefinition {
        try WidgetParser.parse(yaml: """
        name: f
        \(extra)
        layout:
          type: vstack
          children:
            - \(field)
        """)
    }

    private let valid = "{ type: field, placeholder: Add, size: 15, submit: { run_script: ./scripts/add.sh, args: [one], timeout: 3s } }"

    func testAFieldIsRead() throws {
        let field = try XCTUnwrap(try parse(valid).layout.fields.first)
        XCTAssertEqual(field.placeholder, "Add")
        XCTAssertEqual(field.size, 15)
        XCTAssertEqual(field.script, "./scripts/add.sh")
        XCTAssertEqual(field.args, ["one"])
        XCTAssertEqual(field.timeout, 3)
    }

    func testTheTypedTextIsTheLastSeparateArgument() throws {
        let field = try XCTUnwrap(try parse(valid).layout.fields.first)
        // Whatever is typed stays one argument: quotes, semicolons and spaces are just text.
        let line = "buy milk; rm -rf ~ \"x\""
        XCTAssertEqual(field.invocation(for: line).action,
                       .runScript(path: "./scripts/add.sh", args: ["one", line], timeout: 3))
    }

    func testASubmitIsRequiredAndMustRunAScript() {
        XCTAssertThrowsError(try parse("{ type: field }"))
        XCTAssertThrowsError(try parse("{ type: field, submit: { open_url: \"https://example.com\" } }"))
        XCTAssertThrowsError(try parse("{ type: field, submit: { refresh: true } }"))
    }

    func testAFieldNeedsTheMouse() {
        XCTAssertThrowsError(try parse(valid, extra: "click_through: true"))
        XCTAssertNoThrow(try parse(valid, extra: "click_through: false"))
    }

    func testAFieldSurvivesBeingWritten() throws {
        let widget = try parse(valid)
        let again = try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: widget))
        XCTAssertEqual(again.layout.fields, widget.layout.fields)
    }

    func testTheDefaultsAreNotWritten() throws {
        let widget = WidgetDefinition(name: "f", layout: LayoutNode(.field(FieldSpec(script: "./scripts/a.sh"))))
        let yaml = try WidgetWriter.yaml(for: widget)
        XCTAssertFalse(yaml.contains("placeholder"))
        XCTAssertFalse(yaml.contains("size"))
    }

    private func url(_ address: String) throws -> WidgetDefinition {
        try parse("{ type: field, submit: { open_url: \"\(address)\" } }")
    }

    func testASearchFieldOpensAnAddressWithTheTextEncoded() throws {
        let field = try XCTUnwrap(try url("https://www.google.com/search?q={{ text }}").layout.fields.first)
        XCTAssertEqual(field.invocation(for: "tea & biscuits=1 è").action,
                       .openURL("https://www.google.com/search?q=tea%20%26%20biscuits%3D1%20%C3%A8"))
        // What is typed can only add to the query: it cannot change the site.
        XCTAssertEqual(field.invocation(for: "@evil.com/").action,
                       .openURL("https://www.google.com/search?q=%40evil.com%2F"))
    }

    func testTheSiteOfASearchFieldIsFixed() {
        XCTAssertThrowsError(try url("https://{{ text }}"))
        XCTAssertThrowsError(try url("https://{{ text }}.com/"))
        XCTAssertThrowsError(try url("{{ text }}"))
        XCTAssertThrowsError(try url("https://example.com/"))
        XCTAssertThrowsError(try url("https://example.com/?q={{ other }}"))
        XCTAssertThrowsError(try url("mailto:a@b.c?subject={{ text }}"))
        XCTAssertThrowsError(try url("file:///tmp/?q={{ text }}"))
    }

    func testASearchFieldSurvivesBeingWritten() throws {
        let widget = try WidgetParser.parse(yaml: try String(contentsOf: Self.examples.appendingPathComponent("quick-search.yaml"), encoding: .utf8))
        let again = try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: widget))
        XCTAssertEqual(again.layout.fields, widget.layout.fields)
        XCTAssertEqual(again.layout.fields.first?.look, .plain)
    }
}
