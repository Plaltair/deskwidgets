import XCTest
import WidgetCore

final class ResizingTests: XCTestCase {
    private let widget = CGRect(x: 100, y: 100, width: 200, height: 100)

    private func grab(_ x: CGFloat, _ y: CGFloat) -> Resizing.Handle? {
        Resizing.grab(at: CGPoint(x: x, y: y), widget: widget)
    }

    func testEveryEdgeCanBeGrabbedAlongItsWholeLength() {
        XCTAssertEqual(grab(102, 130), .left)
        XCTAssertEqual(grab(298, 170), .right)
        XCTAssertEqual(grab(130, 97), .top)
        XCTAssertEqual(grab(270, 205), .bottom)
        XCTAssertNil(grab(200, 150))
        XCTAssertNil(grab(300, 60))
    }

    func testEveryCornerCanBeGrabbed() {
        XCTAssertEqual(grab(104, 96), .topLeft)
        XCTAssertEqual(grab(296, 104), .topRight)
        XCTAssertEqual(grab(95, 196), .bottomLeft)
        XCTAssertEqual(grab(305, 205), .bottomRight)
    }

    func testOnATinyWidgetTheNearerSideWins() {
        let tiny = CGRect(x: 0, y: 0, width: 60, height: 12)
        XCTAssertEqual(Resizing.grab(at: CGPoint(x: 30, y: 4), widget: tiny), .top)
        XCTAssertEqual(Resizing.grab(at: CGPoint(x: 30, y: 9), widget: tiny), .bottom)
    }

    func testAHandleShowsWhenThePointerComesNear() {
        func shown(_ x: CGFloat, _ y: CGFloat) -> [Resizing.Handle] {
            Resizing.handles(near: CGPoint(x: x, y: y), widget: widget)
        }
        XCTAssertEqual(shown(115, 150), [.left])
        XCTAssertEqual(shown(285, 150), [.right])
        XCTAssertEqual(shown(200, 112), [.top])
        XCTAssertEqual(shown(200, 188), [.bottom])
        XCTAssertEqual(shown(295, 105), [.topRight])
        XCTAssertEqual(shown(200, 150), [])
        let small = CGRect(x: 100, y: 100, width: 80, height: 40)
        XCTAssertEqual(Resizing.handles(near: CGPoint(x: 178, y: 120), widget: small).count, 8)
    }

    func testSquaresSitInTheCornersAndInTheMiddleOfTheEdges() {
        XCTAssertEqual(Resizing.position(of: .topLeft, in: widget), CGPoint(x: 100, y: 100))
        XCTAssertEqual(Resizing.position(of: .right, in: widget), CGPoint(x: 300, y: 150))
        XCTAssertEqual(Resizing.position(of: .bottom, in: widget), CGPoint(x: 200, y: 200))
    }

    func testPullingAwayFromTheWidgetMakesItBigger() {
        let outUpLeft = CGSize(width: -30, height: -20)
        XCTAssertEqual(Resizing.growth(.topLeft, drag: outUpLeft), CGSize(width: 30, height: 20))
        XCTAssertEqual(Resizing.growth(.bottomRight, drag: outUpLeft), CGSize(width: -30, height: -20))
        XCTAssertEqual(Resizing.growth(.left, drag: outUpLeft), CGSize(width: 30, height: 0))
        XCTAssertEqual(Resizing.growth(.top, drag: outUpLeft, centered: true), CGSize(width: 0, height: 40))
    }

    func testTheOppositeSideStaysWhereItWas() {
        // AppKit coordinates: the top is maxY.
        let size = CGSize(width: 260, height: 130)
        let fromTopLeft = Resizing.frame(widget, resizedTo: size, by: .topLeft)
        XCTAssertEqual(fromTopLeft.maxX, widget.maxX)
        XCTAssertEqual(fromTopLeft.minY, widget.minY)
        let fromBottomRight = Resizing.frame(widget, resizedTo: size, by: .bottomRight)
        XCTAssertEqual(fromBottomRight.minX, widget.minX)
        XCTAssertEqual(fromBottomRight.maxY, widget.maxY)
        XCTAssertEqual(fromBottomRight.size, size)
    }

    func testASideBecomesFixedWhenBiggerThanItsContent() {
        XCTAssertEqual(Resizing.side(fixed: nil, start: 100, growth: 60.4, content: 100, limit: 1000), 160)
    }

    func testASideFollowsItsContentAgainWhenDraggedDownToIt() {
        XCTAssertNil(Resizing.side(fixed: 200, start: 200, growth: -93, content: 100, limit: 1000))
        XCTAssertNil(Resizing.side(fixed: 200, start: 200, growth: -500, content: 100, limit: 1000))
        XCTAssertEqual(Resizing.side(fixed: 200, start: 200, growth: -80, content: 100, limit: 1000), 120)
    }

    func testASideNotDraggedStaysAsItWas() {
        XCTAssertNil(Resizing.side(fixed: nil, start: 100, growth: 2, content: 100, limit: 1000))
        XCTAssertEqual(Resizing.side(fixed: 90, start: 90, growth: 0, content: 100, limit: 1000), 90)
    }

    func testASideIsNoLongerThanTheLimit() {
        XCTAssertEqual(Resizing.side(fixed: nil, start: 100, growth: 5000, content: 100, limit: 800), 800)
    }
}
