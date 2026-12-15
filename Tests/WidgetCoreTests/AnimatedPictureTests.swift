import XCTest
@testable import WidgetCore

final class AnimatedPictureTests: XCTestCase {
    private func image(_ extra: String) throws -> ImageSpec {
        let widget = try WidgetParser.parse(yaml: """
        name: t
        layout: { type: image, path: ./a.gif\(extra) }
        """)
        guard case .image(let spec) = widget.layout.kind else { throw XCTSkip("not an image") }
        return spec
    }

    func testAPictureIsStillByDefault() throws {
        let spec = try image("")
        XCTAssertEqual(spec.play, .none)
        XCTAssertEqual(spec.frame, 1)
        XCTAssertFalse(WidgetDefinition(name: "t", layout: LayoutNode(.image(spec))).layout.isInteractive)
    }

    func testPlayAndFrameAreRead() throws {
        let spec = try image(", play: hover, frame: 7")
        XCTAssertEqual(spec.play, .hover)
        XCTAssertEqual(spec.frame, 7)
        XCTAssertEqual(try image(", play: click").play, .click)
    }

    func testBadValuesAreRefused() {
        for extra in [", play: always", ", play: 3", ", frame: 0", ", frame: -2", ", frame: 1.5", ", frame: first"] {
            XCTAssertThrowsError(try image(extra), extra)
        }
    }

    func testAPictureThatMovesNeedsTheMouse() throws {
        let yaml = """
        name: t
        click_through: true
        layout: { type: image, path: ./a.gif, play: click }
        """
        XCTAssertThrowsError(try WidgetParser.parse(yaml: yaml)) { XCTAssertTrue("\($0)".contains("click_through must be false")) }
        // The same inside other elements, and without play it may stay click-through.
        let inside = try WidgetParser.parse(yaml: """
        name: t
        layout:
          type: vstack
          children:
            - { type: image, path: ./a.gif, play: hover }
        """)
        XCTAssertTrue(inside.layout.isInteractive)
        XCTAssertNoThrow(try WidgetParser.parse(yaml: "name: t\nclick_through: true\nlayout: { type: image, path: ./a.gif, frame: 3 }"))
    }

    func testPlayAndFrameSurviveTheWriter() throws {
        for extra in ["", ", play: hover", ", play: click, frame: 12", ", frame: 4"] {
            let widget = WidgetDefinition(name: "t", layout: LayoutNode(.image(try image(extra))))
            let yaml = try WidgetWriter.yaml(for: widget)
            XCTAssertEqual(try WidgetParser.parse(yaml: yaml), widget, extra)
            if extra.isEmpty { XCTAssertFalse(yaml.contains("play"), "defaults are not written") }
        }
    }

    func testTheGifTemplateNeedsNoScript() throws {
        let template = try XCTUnwrap(WidgetTemplate.all.first { $0.id == "gif" })
        let definition = try template.definition()
        XCTAssertNil(definition.source)
        XCTAssertNil(template.dataSource)
        guard case .image(let spec) = definition.layout.kind else { return XCTFail("not an image") }
        XCTAssertEqual(spec.play, .hover)
        XCTAssertFalse(definition.clickThrough)
    }
}
