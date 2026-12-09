import XCTest
@testable import WidgetCore

final class ShadowGradientTests: XCTestCase {
    private func parse(_ node: String) throws -> LayoutNode {
        try WidgetParser.parse(yaml: "name: t\nlayout: \(node)\n").layout
    }

    private func error(_ node: String) -> String? {
        do { _ = try parse(node); return nil } catch { return "\(error)" }
    }

    // MARK: shadow

    func testShadowDefaultsAndCustomValues() throws {
        let plain = try parse("{ type: text, value: x, shadow: {} }")
        XCTAssertEqual(plain.style.shadow, ShadowSpec())
        XCTAssertEqual(ShadowSpec().radius, 4)
        XCTAssertEqual(ShadowSpec().y, 1)

        let custom = try parse("{ type: text, value: x, shadow: { color: \"#112233\", radius: 10, x: 2, y: 3 } }")
        XCTAssertEqual(custom.style.shadow, ShadowSpec(color: .fixed(FixedColor("#112233")!), radius: 10, x: 2, y: 3))
        XCTAssertNil(try parse("{ type: text, value: x }").style.shadow, "no shadow unless asked")
    }

    func testShadowWorksOnAnyComponentAndTakesTemplatedColors() throws {
        XCTAssertNotNil(try parse("{ type: icon, name: sun.max, shadow: { radius: 2 } }").style.shadow)
        XCTAssertNotNil(try parse("{ type: vstack, shadow: { radius: 8 }, children: [] }").style.shadow)
        let templated = try parse("{ type: text, value: x, shadow: { color: \"{{ c }}\" } }")
        XCTAssertEqual(templated.style.shadow?.color, .template("{{ c }}"))
    }

    func testShadowErrors() {
        XCTAssertTrue(error("{ type: text, value: x, shadow: { radius: -1 } }")?.contains("shadow.radius must be at least 0") ?? false)
        XCTAssertTrue(error("{ type: text, value: x, shadow: { radius: 500 } }")?.contains("at most 100") ?? false)
        XCTAssertTrue(error("{ type: text, value: x, shadow: { blur: 3 } }")?.contains("unknown key 'blur'") ?? false)
        XCTAssertTrue(error("{ type: text, value: x, shadow: { color: red } }")?.contains("invalid shadow.color") ?? false)
        XCTAssertTrue(error("{ type: text, value: x, shadow: { x: left } }")?.contains("shadow.x must be a number") ?? false)
    }

    // MARK: gradient

    func testGradientParsesColorsAndAngle() throws {
        let node = try parse("{ type: vstack, children: [], background: { gradient: { colors: [\"#FF0000\", \"#0000FF80\"], angle: 90 }, radius: 12 } }")
        let gradient = try XCTUnwrap(node.style.background?.gradient)
        XCTAssertEqual(gradient.colors, [.fixed(FixedColor("#FF0000")!), .fixed(FixedColor("#0000FF80")!)])
        XCTAssertEqual(gradient.angle, 90)
        XCTAssertEqual(node.style.background?.radius, 12)
    }

    func testGradientDefaultsToTopToBottomAndCanSitOnAMaterial() throws {
        let node = try parse("{ type: vstack, children: [], background: { material: hudWindow, gradient: { colors: [\"#00000000\", \"#000000CC\"] } } }")
        XCTAssertEqual(node.style.background?.gradient?.angle, 180)
        XCTAssertEqual(node.style.background?.material, .hudWindow)
    }

    func testGradientAcceptsTemplatesAndSixColors() throws {
        _ = try parse("{ type: vstack, children: [], background: { gradient: { colors: [\"{{ a }}\", accent, white, black, clear, \"#123456\"] } } }")
    }

    func testGradientErrors() {
        func message(_ g: String) -> String { error("{ type: vstack, children: [], background: { gradient: \(g) } }") ?? "" }
        XCTAssertTrue(message("{ angle: 90 }").contains("missing required key 'colors'"))
        XCTAssertTrue(message("{ colors: \"#FF0000\" }").contains("must be a list"))
        XCTAssertTrue(message("{ colors: [\"#FF0000\"] }").contains("at least 2"))
        XCTAssertTrue(message("{ colors: [a, b, c, d, e, f, g] }").contains("at most 6"))
        XCTAssertTrue(message("{ colors: [\"#FF0000\", nope] }").contains("invalid gradient color 'nope'"))
        XCTAssertTrue(message("{ colors: [white, black], angle: 400 }").contains("at most 360"))
        XCTAssertTrue(message("{ colors: [white, black], direction: down }").contains("unknown key 'direction'"))
    }

    func testGradientLineFollowsTheAngleLikeCSS() {
        func points(_ angle: Double) -> [Double] {
            let p = GradientSpec(colors: [], angle: angle).unitPoints
            return [p.start.x, p.start.y, p.end.x, p.end.y].map { ($0 * 1000).rounded() / 1000 }
        }
        XCTAssertEqual(points(180), [0.5, 0, 0.5, 1], "top to bottom")
        XCTAssertEqual(points(0), [0.5, 1, 0.5, 0], "bottom to top")
        XCTAssertEqual(points(90), [0, 0.5, 1, 0.5], "left to right")
        XCTAssertEqual(points(270), [1, 0.5, 0, 0.5], "right to left")
        XCTAssertEqual(points(135), [0, 0, 1, 1], "top-left corner to bottom-right corner")
        XCTAssertEqual(points(45), [0, 1, 1, 0], "bottom-left corner to top-right corner")
    }

    // MARK: automatic room for shadows

    private func margins(_ yaml: String) throws -> Insets {
        try WidgetParser.parse(yaml: "name: t\nlayout:\n\(yaml)\n").layout.shadowMargins
    }

    func testNoShadowNeedsNoRoom() throws {
        XCTAssertEqual(try margins("  type: text\n  value: x"), .zero)
    }

    func testAShadowReachesTwiceItsRadiusMovedByItsOffset() throws {
        XCTAssertEqual(ShadowSpec(radius: 10, x: 0, y: 4).reach, Insets(top: 16, leading: 20, bottom: 24, trailing: 20))
        XCTAssertEqual(ShadowSpec(radius: 2, x: 10, y: 0).reach, Insets(top: 4, leading: 0, bottom: 4, trailing: 14),
                       "pushed right: nothing reaches the left")
        XCTAssertEqual(try margins("  type: text\n  value: x\n  shadow: { radius: 10, y: 4 }"),
                       Insets(top: 16, leading: 20, bottom: 24, trailing: 20))
    }

    func testPaddingAroundAShadowedChildIsRoomAlready() throws {
        let inside = try margins("""
          type: vstack
          padding: 34
          children:
            - { type: text, value: x, shadow: { radius: 12, y: 5 } }
        """)
        XCTAssertEqual(inside, .zero, "29 points of shadow fit in 34 points of padding")

        let partly = try margins("""
          type: vstack
          padding: { top: 10, bottom: 10, leading: 30, trailing: 30 }
          children:
            - { type: text, value: x, shadow: { radius: 12, y: 5 } }
        """)
        XCTAssertEqual(partly, Insets(top: 9, leading: 0, bottom: 19, trailing: 0), "only what the padding does not cover")
    }

    func testTheLargestShadowInTheTreeWinsOnEachSide() throws {
        let tree = try margins("""
          type: hstack
          children:
            - { type: text, value: a, shadow: { radius: 5 } }
            - type: zstack
              children:
                - { type: icon, name: x, shadow: { radius: 20, x: 6 } }
            - type: list
              items: "{{ rows }}"
              item: { type: text, value: b, shadow: { radius: 8, y: 8 } }
        """)
        XCTAssertEqual(tree, Insets(top: 39, leading: 34, bottom: 41, trailing: 46), "the icon wins (radius 20, default y of 1, x of 6)")
    }

    func testAShadowOnTheWidgetItselfNeedsRoom() throws {
        let card = try margins("""
          type: hstack
          padding: 20
          background: { material: hudWindow, radius: 28 }
          shadow: { color: "#00000040", radius: 12, y: 5 }
          children: []
        """)
        XCTAssertEqual(card, ShadowSpec(radius: 12, y: 5).reach)
    }

    func testTheWindowGrowsAroundTheContentWithoutMovingIt() {
        let content = CGRect(x: 100, y: 200, width: 300, height: 120)
        let window = Placement.windowFrame(contentFrame: content, margins: Insets(top: 10, leading: 20, bottom: 30, trailing: 40))
        XCTAssertEqual(window, CGRect(x: 80, y: 170, width: 360, height: 160))
        XCTAssertEqual(window.insetBy(dx: 0, dy: 0), window)
        // the content is where it was asked to be inside the bigger window: 20 from the left, 30 above the bottom edge
        XCTAssertEqual(content.minX - window.minX, 20)
        XCTAssertEqual(content.minY - window.minY, 30)
        XCTAssertEqual(Placement.windowFrame(contentFrame: content, margins: .zero), content)
    }
}
