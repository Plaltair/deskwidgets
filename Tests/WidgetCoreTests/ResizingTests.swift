import XCTest
import WidgetCore

final class ResizingTests: XCTestCase {
    func testTheHandleIsAwayFromTheAnchor() {
        XCTAssertEqual(Resizing.handle(for: .topLeft), .init(isLeading: false, isTop: false))
        XCTAssertEqual(Resizing.handle(for: .topRight), .init(isLeading: true, isTop: false))
        XCTAssertEqual(Resizing.handle(for: .bottomRight), .init(isLeading: true, isTop: true))
    }

    func testDraggingAwayFromTheWidgetMakesItBigger() {
        // Anchored top right: left and down are outwards.
        XCTAssertEqual(Resizing.growth(anchor: .topRight, drag: CGSize(width: -30, height: 20)),
                       CGSize(width: 30, height: 20))
        XCTAssertEqual(Resizing.growth(anchor: .bottomLeft, drag: CGSize(width: 30, height: -20)),
                       CGSize(width: 30, height: 20))
        XCTAssertEqual(Resizing.growth(anchor: .center, drag: CGSize(width: 10, height: 10)),
                       CGSize(width: 20, height: 20))
    }

    private let widget = CGRect(x: 100, y: 100, width: 200, height: 100)
    private let bottomRight = Resizing.Corner(isLeading: false, isTop: false)

    func testTheWholeEdgeCanBeGrabbed() {
        func grab(_ x: CGFloat, _ y: CGFloat) -> Resizing.Sides? {
            Resizing.grab(at: CGPoint(x: x, y: y), widget: widget, corner: bottomRight)
        }
        XCTAssertEqual(grab(298, 110), .widthOnly)
        XCTAssertEqual(grab(120, 205), .heightOnly)
        XCTAssertEqual(grab(305, 196), .both)
        XCTAssertNil(grab(200, 150))
        XCTAssertNil(grab(102, 150))  // The left edge cannot be pulled.
        XCTAssertNil(grab(300, 60))
    }

    func testAHandleShowsWhenThePointerComesNear() {
        func shown(_ x: CGFloat, _ y: CGFloat, _ widget: CGRect) -> [Resizing.Sides] {
            Resizing.handles(near: CGPoint(x: x, y: y), widget: widget, corner: bottomRight)
        }
        XCTAssertEqual(shown(285, 120, widget), [.widthOnly])
        XCTAssertEqual(shown(150, 185, widget), [.heightOnly])
        XCTAssertEqual(shown(295, 195, widget), [.both])
        XCTAssertEqual(shown(200, 150, widget), [])
        let small = CGRect(x: 100, y: 100, width: 80, height: 40)
        XCTAssertEqual(shown(178, 120, small), [.both, .widthOnly, .heightOnly])
    }

    func testSquaresSitInTheCornerAndInTheMiddleOfTheEdges() {
        XCTAssertEqual(Resizing.position(of: .both, widget: widget, corner: bottomRight), CGPoint(x: 300, y: 200))
        XCTAssertEqual(Resizing.position(of: .widthOnly, widget: widget, corner: bottomRight), CGPoint(x: 300, y: 150))
        XCTAssertEqual(Resizing.position(of: .heightOnly, widget: widget, corner: bottomRight), CGPoint(x: 200, y: 200))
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
