import XCTest
@testable import WidgetCore

final class SnappingTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)

    private func snap(_ x: CGFloat, _ y: CGFloat, others: [CGRect] = []) -> (frame: CGRect, guides: [Snapping.Guide]) {
        Snapping.snap(CGRect(x: x, y: y, width: 100, height: 50), in: screen, others: others)
    }

    func testFarFromEverythingItMovesFreely() {
        let result = snap(200, 200)
        XCTAssertEqual(result.frame.origin, CGPoint(x: 200, y: 200))
        XCTAssertEqual(result.guides, [])
    }

    func testItJumpsToTheMarginOfACorner() {
        let result = snap(871, 722)  // 24 from the right edge is 876, 24 from the top is 726
        XCTAssertEqual(result.frame.origin, CGPoint(x: 876, y: 726))
        XCTAssertEqual(result.guides, [Snapping.Guide(.vertical, 976), Snapping.Guide(.horizontal, 776)])
    }

    func testItJumpsToTheEdgeAndTheCenterOfTheScreen() {
        XCTAssertEqual(snap(3, 200).frame.minX, 0)
        let centered = snap(447, 378)
        XCTAssertEqual(centered.frame.midX, 500)
        XCTAssertEqual(centered.frame.midY, 400)
    }

    func testItAlignsWithAnotherWidget() {
        let other = CGRect(x: 200, y: 500, width: 180, height: 90)
        let left = snap(205, 200, others: [other])
        XCTAssertEqual(left.frame.minX, 200)
        XCTAssertEqual(left.guides, [Snapping.Guide(.vertical, 200)])
        XCTAssertEqual(snap(277, 200, others: [other]).frame.maxX, 380, "right edges")
        XCTAssertEqual(snap(242, 200, others: [other]).frame.midX, 290, "centers")
    }

    func testItSitsNextToAnotherWidgetWithAGap() {
        let other = CGRect(x: 300, y: 300, width: 100, height: 50)
        let right = snap(415, 303, others: [other])
        XCTAssertEqual(right.frame.origin, CGPoint(x: 412, y: 300))
        let below = snap(302, 235, others: [other])
        XCTAssertEqual(below.frame.origin, CGPoint(x: 300, y: 238))
    }

    func testTheNearestLineWins() {
        let near = CGRect(x: 205, y: 600, width: 300, height: 50)
        let far = CGRect(x: 197, y: 500, width: 300, height: 50)
        XCTAssertEqual(snap(204, 200, others: [far, near]).frame.minX, 205)
    }

    func testEverythingThatLinesUpIsShown() {
        let other = CGRect(x: 200, y: 500, width: 100, height: 50)
        XCTAssertEqual(snap(202, 200, others: [other]).guides.map(\.position), [200, 250, 300])
    }
}
