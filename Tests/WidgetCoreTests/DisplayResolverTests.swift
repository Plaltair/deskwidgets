import XCTest
@testable import WidgetCore

final class DisplayResolverTests: XCTestCase {
    let displays = [
        DisplayInfo(name: "Built-in Retina Display", visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944)),
        DisplayInfo(name: "LG UltraFine", visibleFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1415)),
    ]

    func testMainIsTheFirstDisplay() {
        XCTAssertEqual(DisplayResolver.resolve(.main, in: displays), .init(index: 0, isFallback: false))
    }

    func testIndex() {
        XCTAssertEqual(DisplayResolver.resolve(.index(1), in: displays), .init(index: 1, isFallback: false))
        XCTAssertEqual(DisplayResolver.resolve(.index(0), in: displays), .init(index: 0, isFallback: false))
    }

    func testNameIsCaseInsensitive() {
        XCTAssertEqual(DisplayResolver.resolve(.named("lg ultrafine"), in: displays), .init(index: 1, isFallback: false))
    }

    func testMissingDisplayFallsBackToMain() {
        XCTAssertEqual(DisplayResolver.resolve(.index(5), in: displays), .init(index: 0, isFallback: true))
        XCTAssertEqual(DisplayResolver.resolve(.named("Dell"), in: displays), .init(index: 0, isFallback: true))
        // ...and goes back when the display returns
        XCTAssertEqual(DisplayResolver.resolve(.named("Dell"), in: displays + [DisplayInfo(name: "Dell", visibleFrame: .zero)]),
                       .init(index: 2, isFallback: false))
    }

    func testDisconnectingTheOnlyExternalDisplay() {
        XCTAssertEqual(DisplayResolver.resolve(.index(1), in: Array(displays.prefix(1))), .init(index: 0, isFallback: true))
    }

    func testNoDisplays() {
        XCTAssertNil(DisplayResolver.resolve(.main, in: []))
    }

    func testPlacementOnSecondDisplayUsesItsOrigin() {
        let frame = Placement.frame(anchor: .topRight, offset: CGPoint(x: -20, y: 20), size: CGSize(width: 200, height: 100),
                                    in: displays[1].visibleFrame)
        XCTAssertEqual(frame.origin.x, 1512 + 2560 - 200 - 20)
        XCTAssertEqual(frame.origin.y, 1415 - 100 - 20)
    }
}
