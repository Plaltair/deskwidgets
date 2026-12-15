import XCTest
@testable import WidgetUI

final class AnimatedPictureFramesTests: XCTestCase {
    private let gif = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Examples/widgets/images/gif/loop.gif")

    func testTheExampleGifHasItsFrames() throws {
        let picture = try XCTUnwrap(AnimatedPicture(url: gif))
        XCTAssertEqual(picture.count, 24)
        XCTAssertEqual(picture.pixelSize, CGSize(width: 240, height: 240))
        XCTAssertEqual(picture.total, 24 * 0.05, accuracy: 0.001)
        XCTAssertNotNil(picture.frame(0))
        XCTAssertNotNil(picture.frame(23))
        XCTAssertNotNil(picture.frame(99), "past the last frame is the last one")
    }

    func testTimeGoesRoundTheFrames() throws {
        let picture = try XCTUnwrap(AnimatedPicture(url: gif))
        XCTAssertEqual(picture.index(at: 0), 0)
        XCTAssertEqual(picture.index(at: 0.06), 1)
        XCTAssertEqual(picture.index(at: 1.19), 23)
        XCTAssertEqual(picture.index(at: 1.21), 0, "the loop starts again")
        XCTAssertEqual(picture.index(at: -0.01), 23)
    }

    func testAnOrdinaryPictureIsNotAnAnimation() throws {
        let png = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { _ in NSColor.red.setFill(); return true }
        let data = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation))?.representation(using: .png, properties: [:]))
        try data.write(to: png)
        defer { try? FileManager.default.removeItem(at: png) }
        XCTAssertNil(AnimatedPicture(url: png))
        XCTAssertNil(AnimatedPicture(url: png.appendingPathExtension("missing")))
    }
}
