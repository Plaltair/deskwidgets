import XCTest
@testable import WidgetCore

final class SourceEventTests: XCTestCase {
    private func yaml(_ on: String) -> String {
        """
        name: w
        source:
          script: ./s.sh
          on: \(on)
        layout: { type: text, value: hi }
        """
    }

    private func parse(_ text: String) throws -> WidgetDefinition {
        try WidgetParser.parse(yaml: text)
    }

    func testEventsAreRead() throws {
        let source = try XCTUnwrap(parse(yaml("[power, day, { file: ../notes.txt }]")).source)
        XCTAssertEqual(source.on, [.power, .day, .file("../notes.txt")])
    }

    func testEveryWordIsReadAndWritten() throws {
        let words = SourceEvent.named.compactMap(\.name)
        XCTAssertEqual(words.count, SourceEvent.named.count)
        let widget = try parse(yaml("[\(words.joined(separator: ", "))]"))
        XCTAssertEqual(widget.source?.on, SourceEvent.named)
        XCTAssertEqual(try parse(WidgetWriter.yaml(for: widget)).source, widget.source)
    }

    func testNoEventsByDefault() throws {
        XCTAssertEqual(try parse(yaml("[]")).source?.on, [])
    }

    func testWrongEventsAreRefused() {
        for bad in ["power", "[wifi]", "[file]", "[{ folder: x }]", "[{ file: '' }]", "[{ file: '{{ a }}' }]", "[{}]"] {
            XCTAssertThrowsError(try parse(yaml(bad)), bad)
        }
    }

    func testTheWriterKeepsEvents() throws {
        let widget = try parse(yaml("[day, power, { file: \"~/My Folder, [1]\" }]"))
        XCTAssertEqual(try parse(WidgetWriter.yaml(for: widget)).source, widget.source)
    }

    func testNeverNeedsAnEvent() throws {
        func widget(_ on: String) -> String { yaml(on).replacingOccurrences(of: "  on:", with: "  interval: never\n  on:") }
        let parsed = try parse(widget("[power]"))
        XCTAssertEqual(parsed.source?.interval, SourceSpec.never)
        XCTAssertEqual(try parse(WidgetWriter.yaml(for: parsed)).source, parsed.source)
        XCTAssertThrowsError(try parse(widget("[]")))
    }
}
