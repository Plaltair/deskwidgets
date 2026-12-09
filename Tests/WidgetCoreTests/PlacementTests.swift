import XCTest
@testable import WidgetCore

final class PlacementTests: XCTestCase {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let size = CGSize(width: 100, height: 50)

    func testTopRightWithMargin() {
        let f = Placement.frame(anchor: .topRight, offset: CGPoint(x: -24, y: 24), size: size, in: screen)
        XCTAssertEqual(f.origin.x, 876)
        XCTAssertEqual(f.origin.y, 726)
    }

    func testBottomLeft() {
        let f = Placement.frame(anchor: .bottomLeft, offset: .zero, size: size, in: screen)
        XCTAssertEqual(f.origin, .zero)
    }

    func testCenter() {
        let f = Placement.frame(anchor: .center, offset: .zero, size: size, in: screen)
        XCTAssertEqual(f.midX, 500)
        XCTAssertEqual(f.midY, 400)
    }

    func testSecondaryDisplayOrigin() {
        let second = CGRect(x: 1000, y: 0, width: 800, height: 600)
        let f = Placement.frame(anchor: .topLeft, offset: .zero, size: size, in: second)
        XCTAssertEqual(f.origin.x, 1000)
        XCTAssertEqual(f.origin.y, 550)
    }

    // MARK: Off-screen detection

    func testVisibleFraction() {
        XCTAssertEqual(Placement.visibleFraction(of: CGRect(x: 10, y: 10, width: 100, height: 50), in: screen), 1)
        XCTAssertEqual(Placement.visibleFraction(of: CGRect(x: 950, y: 10, width: 100, height: 50), in: screen), 0.5, accuracy: 0.001)
        XCTAssertEqual(Placement.visibleFraction(of: CGRect(x: 0, y: -500, width: 100, height: 50), in: screen), 0)
        XCTAssertEqual(Placement.visibleFraction(of: .zero, in: screen), 1, "an empty frame is not reported")
    }

    func testNoWarningWhenOnScreen() {
        let f = Placement.frame(anchor: .topRight, offset: CGPoint(x: -24, y: 24), size: size, in: screen)
        XCTAssertNil(Placement.offScreenWarning(name: "w", anchor: .topRight, offset: CGPoint(x: -24, y: 24), frame: f, in: screen))
    }

    func testBottomAnchorWithPositiveYWarnsAboutTheSign() throws {
        let offset = CGPoint(x: -24, y: 256)
        let f = Placement.frame(anchor: .bottomRight, offset: offset, size: size, in: screen)
        let message = try XCTUnwrap(Placement.offScreenWarning(name: "battery", anchor: .bottomRight, offset: offset, frame: f, in: screen))
        XCTAssertTrue(message.hasPrefix("battery: the widget is outside the screen"))
        XCTAssertTrue(message.contains("bottom-right"))
        XCTAssertTrue(message.contains("use a negative y"))
    }

    func testRightAnchorWithPositiveXWarnsAboutTheSign() throws {
        let offset = CGPoint(x: 400, y: 24)
        let f = Placement.frame(anchor: .topRight, offset: offset, size: size, in: screen)
        let message = try XCTUnwrap(Placement.offScreenWarning(name: "w", anchor: .topRight, offset: offset, frame: f, in: screen))
        XCTAssertTrue(message.contains("use a negative x"))
    }

    func testPartiallyHiddenReportsThePercentage() throws {
        let offset = CGPoint(x: 80, y: 0)  // 80 of 100 points past the right edge
        let f = Placement.frame(anchor: .topRight, offset: offset, size: size, in: screen)
        let message = try XCTUnwrap(Placement.offScreenWarning(name: "w", anchor: .topRight, offset: offset, frame: f, in: screen))
        XCTAssertTrue(message.contains("partly outside the screen (20% visible)"), message)
    }

    func testASmallOverflowIsReportedToo() throws {
        // x: +24 on a right anchor: the usual sign mistake, only a few points off the edge.
        let offset = CGPoint(x: 24, y: 0)
        let f = Placement.frame(anchor: .bottomRight, offset: offset, size: size, in: screen)
        let message = try XCTUnwrap(Placement.offScreenWarning(name: "music", anchor: .bottomRight, offset: offset, frame: f, in: screen))
        XCTAssertTrue(message.contains("76% visible"), message)
        XCTAssertTrue(message.contains("use a negative x"))
    }

    // MARK: Centered on one axis

    func testTopCenterCentersHorizontally() {
        let f = Placement.frame(anchor: .topCenter, offset: CGPoint(x: 0, y: 24), size: size, in: screen)
        XCTAssertEqual(f.origin.x, 450)   // (1000 - 100) / 2
        XCTAssertEqual(f.origin.y, 726)   // 800 - 50 - 24
    }

    func testBottomCenterSitsOnTheBottomEdge() {
        let f = Placement.frame(anchor: .bottomCenter, offset: CGPoint(x: 10, y: -24), size: size, in: screen)
        XCTAssertEqual(f.origin.x, 460)
        XCTAssertEqual(f.origin.y, 24)
    }

    func testLeftCenterCentersVertically() {
        let f = Placement.frame(anchor: .leftCenter, offset: CGPoint(x: 24, y: 0), size: size, in: screen)
        XCTAssertEqual(f.origin.x, 24)
        XCTAssertEqual(f.origin.y, 375)   // (800 - 50) / 2
    }

    func testRightCenterTouchesTheRightEdge() {
        let f = Placement.frame(anchor: .rightCenter, offset: CGPoint(x: -24, y: 0), size: size, in: screen)
        XCTAssertEqual(f.origin.x, 876)   // 1000 - 100 - 24
        XCTAssertEqual(f.origin.y, 375)
    }

    func testCenteredAnchorsParseAndAreListedInErrors() throws {
        for anchor in ["top-center", "bottom-center", "left-center", "right-center"] {
            let d = try WidgetParser.parse(yaml: "name: t\nposition: \(anchor)\nlayout: { type: text, value: x }\n")
            XCTAssertEqual(d.position.rawValue, anchor)
        }
        XCTAssertThrowsError(try WidgetParser.parse(yaml: "name: t\nposition: middle\nlayout: { type: text, value: x }\n")) {
            XCTAssertTrue("\($0)".contains("top-center"), "the error must list the new values")
        }
    }

    func testOffSignHintAlsoCoversCenteredAnchors() throws {
        let offset = CGPoint(x: 0, y: 300)
        let f = Placement.frame(anchor: .bottomCenter, offset: offset, size: size, in: screen)
        let message = try XCTUnwrap(Placement.offScreenWarning(name: "w", anchor: .bottomCenter, offset: offset, frame: f, in: screen))
        XCTAssertTrue(message.contains("use a negative y"))
    }

    func testCenteredAnchorsAcceptEitherWordOrder() throws {
        let pairs = ["center-top": WidgetAnchor.topCenter, "center-bottom": .bottomCenter,
                     "center-left": .leftCenter, "center-right": .rightCenter]
        for (text, anchor) in pairs {
            let d = try WidgetParser.parse(yaml: "name: t\nposition: \(text)\nlayout: { type: text, value: x }\n")
            XCTAssertEqual(d.position, anchor, text)
        }
    }
}
