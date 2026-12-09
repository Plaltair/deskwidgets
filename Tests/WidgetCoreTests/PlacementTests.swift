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
}
