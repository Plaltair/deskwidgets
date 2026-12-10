import XCTest
import WidgetCore

final class ButtonSideTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)

    private func isLeft(_ x: CGFloat, others: [CGRect] = []) -> Bool {
        ButtonSide.isLeft(of: CGRect(x: x, y: 100, width: 200, height: 100), others: others, reach: 34, in: screen)
    }

    func testTheButtonsFaceTheMiddleOfTheScreen() {
        XCTAssertFalse(isLeft(100))
        XCTAssertTrue(isLeft(700))
    }

    func testTheyStayOnScreen() {
        // Almost as wide as the screen, with room only on the right.
        let wide = CGRect(x: 10, y: 100, width: 940, height: 100)
        XCTAssertFalse(ButtonSide.isLeft(of: wide, others: [], reach: 34, in: screen))
    }

    func testTheyMoveAwayFromAWidgetNextToThem() {
        let neighbor = CGRect(x: 312, y: 120, width: 200, height: 100)
        XCTAssertTrue(isLeft(100, others: [neighbor]))
    }

    func testWithBothSidesTakenTheyFaceTheMiddle() {
        let right = CGRect(x: 312, y: 100, width: 50, height: 100)
        let left = CGRect(x: 40, y: 100, width: 50, height: 100)
        XCTAssertFalse(isLeft(100, others: [left, right]))
    }
}
