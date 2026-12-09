import XCTest
@testable import WidgetCore

final class WidgetParserTests: XCTestCase {
    static let example = """
    name: cpu
    position: top-right
    offset: { x: -24, y: 24 }
    display: main
    click_through: true

    source:
      script: ./scripts/cpu.sh
      interval: 2s
      timeout: 5s
      format: json

    layout:
      type: vstack
      spacing: 6
      padding: 12
      background: { material: hudWindow, radius: 14 }
      children:
        - type: text
          value: "CPU {{ cpu.percent }}%"
          font: { size: 16, weight: semibold }
        - type: bar
          value: "{{ cpu.percent }}"
          max: 100
          color: "#4ADE80"
    """

    func testParsesBriefExample() throws {
        let w = try WidgetParser.parse(yaml: Self.example, file: "cpu.yaml")
        XCTAssertEqual(w.name, "cpu")
        XCTAssertEqual(w.position, .topRight)
        XCTAssertEqual(w.offset, Offset(x: -24, y: 24))
        XCTAssertEqual(w.display, .main)
        XCTAssertTrue(w.clickThrough)
        XCTAssertEqual(w.source, SourceSpec(script: "./scripts/cpu.sh", interval: 2, timeout: 5, format: .json))
        XCTAssertEqual(w.layout.style.padding, Insets(all: 12))
        XCTAssertEqual(w.layout.style.background, BackgroundSpec(material: .hudWindow, radius: 14))
        guard case .vstack(let stack) = w.layout.kind else { return XCTFail("expected vstack") }
        XCTAssertEqual(stack.spacing, 6)
        XCTAssertEqual(stack.children.count, 2)
        guard case .text(let text) = stack.children[0].kind else { return XCTFail("expected text") }
        XCTAssertEqual(text.value, "CPU {{ cpu.percent }}%")
        XCTAssertEqual(text.font, FontSpec(size: 16, weight: .semibold))
        guard case .bar(let bar) = stack.children[1].kind else { return XCTFail("expected bar") }
        XCTAssertEqual(bar.max, 100)
        XCTAssertEqual(bar.color, .fixed(FixedColor("#4ADE80")!))
    }

    func testDefaults() throws {
        let w = try WidgetParser.parse(yaml: "name: a\nlayout: { type: spacer }")
        XCTAssertEqual(w.position, .topLeft)
        XCTAssertEqual(w.offset, .zero)
        XCTAssertEqual(w.display, .main)
        XCTAssertFalse(w.clickThrough)
        XCTAssertNil(w.source)
    }

    func testDisplayVariants() throws {
        func display(_ v: String) throws -> DisplaySelector {
            try WidgetParser.parse(yaml: "name: a\ndisplay: \(v)\nlayout: { type: spacer }").display
        }
        XCTAssertEqual(try display("main"), .main)
        XCTAssertEqual(try display("1"), .index(1))
        XCTAssertEqual(try display("\"LG UltraFine\""), .named("LG UltraFine"))
    }

    func testIconAndHStack() throws {
        let yaml = """
        name: a
        layout:
          type: hstack
          alignment: top
          children:
            - { type: icon, name: battery.100, size: 20, weight: bold, color: accent }
            - { type: spacer, min_length: 4 }
        """
        let w = try WidgetParser.parse(yaml: yaml)
        guard case .hstack(let s) = w.layout.kind else { return XCTFail() }
        XCTAssertEqual(s.alignment, .top)
        XCTAssertEqual(s.children[0].kind, .icon(IconSpec(name: "battery.100", size: 20, weight: .bold, color: .fixed(.accent))))
        XCTAssertEqual(s.children[1].kind, .spacer(minLength: 4))
    }

    func testPaddingMapping() throws {
        let yaml = "name: a\nlayout: { type: spacer, padding: { horizontal: 8, top: 2 } }"
        let w = try WidgetParser.parse(yaml: yaml)
        XCTAssertEqual(w.layout.style.padding, Insets(top: 2, leading: 8, bottom: 0, trailing: 8))
    }

    func testColorTemplateIsKept() throws {
        let yaml = "name: a\nlayout: { type: text, value: x, color: \"{{ v > 80 ? '#F00' : '#0F0' }}\" }"
        let w = try WidgetParser.parse(yaml: yaml)
        guard case .text(let t) = w.layout.kind else { return XCTFail() }
        XCTAssertEqual(t.color, .template("{{ v > 80 ? '#F00' : '#0F0' }}"))
        XCTAssertEqual(t.color?.resolved(using: { _ in "#FF0000" }), FixedColor("#FF0000"))
    }

    // MARK: Errors

    private func failure(_ yaml: String, file: String = "w.yaml") -> WidgetError? {
        do { _ = try WidgetParser.parse(yaml: yaml, file: file); return nil } catch { return error as? WidgetError }
    }

    func testMissingName() {
        let e = failure("layout: { type: spacer }")
        XCTAssertEqual(e?.message, "missing required key 'name'")
    }

    func testMissingLayout() {
        XCTAssertEqual(failure("name: a")?.message, "missing required key 'layout'")
    }

    func testEmptyFile() {
        XCTAssertEqual(failure("")?.message, "the file is empty")
    }

    func testInvalidName() {
        XCTAssertTrue(failure("name: \"a b\"\nlayout: { type: spacer }")?.message.contains("invalid name") == true)
    }

    func testUnknownKeyReportsLine() {
        let e = failure("name: a\nlayout: { type: spacer }\nbogus: 1")
        XCTAssertEqual(e?.line, 3)
        XCTAssertEqual(e?.file, "w.yaml")
        XCTAssertTrue(e?.message.contains("unknown key 'bogus'") == true)
        XCTAssertTrue(e?.description.hasPrefix("w.yaml:3:") == true)
    }

    func testUnknownComponent() {
        let e = failure("name: a\nlayout:\n  type: carousel")
        XCTAssertEqual(e?.line, 3)
        XCTAssertTrue(e?.message.contains("unknown component type 'carousel'") == true)
    }

    func testNestedErrorLine() {
        let yaml = """
        name: a
        layout:
          type: vstack
          children:
            - type: text
              value: ok
            - type: bar
              value: "1"
              max: abc
        """
        let e = failure(yaml)
        XCTAssertEqual(e?.line, 9)
        XCTAssertEqual(e?.message, "max must be a number")
    }

    func testIntervalFloor() {
        let yaml = "name: a\nsource: { script: s.sh, interval: 100ms }\nlayout: { type: spacer }"
        XCTAssertEqual(failure(yaml)?.message, "source.interval must be at least 500ms")
        let ok = "name: a\nsource: { script: s.sh, interval: 500ms }\nlayout: { type: spacer }"
        XCTAssertNil(failure(ok))
    }

    func testBadEnumsAndColors() {
        XCTAssertTrue(failure("name: a\nposition: middle\nlayout: { type: spacer }")?.message.contains("invalid position") == true)
        XCTAssertTrue(failure("name: a\nlayout: { type: text, value: x, color: \"#GGG\" }")?.message.contains("invalid color") == true)
        XCTAssertTrue(failure("name: a\nlayout: { type: text, value: x, font: { weight: huge } }")?.message.contains("invalid font.weight") == true)
    }

    func testWrongAlignmentForStack() {
        let e = failure("name: a\nlayout: { type: vstack, alignment: top }")
        XCTAssertTrue(e?.message.contains("not valid for vstack") == true)
    }

    func testRangeChecks() {
        XCTAssertNotNil(failure("name: a\nlayout: { type: spacer, opacity: 2 }"))
        XCTAssertNotNil(failure("name: a\nlayout: { type: bar, value: \"1\", max: 0 }"))
        XCTAssertNotNil(failure("name: a\nlayout: { type: text, value: x, line_limit: 0 }"))
    }

    func testInvalidYAMLHasLocation() {
        let e = failure("name: a\nlayout: [unclosed")
        XCTAssertNotNil(e?.line)
        XCTAssertTrue(e?.message.hasPrefix("invalid YAML") == true)
    }

    func testMissingRequiredFields() {
        XCTAssertEqual(failure("name: a\nlayout: { type: text }")?.message, "text is missing required key 'value'")
        XCTAssertEqual(failure("name: a\nlayout: { type: icon }")?.message, "icon is missing required key 'name'")
        XCTAssertEqual(failure("name: a\nsource: {}\nlayout: { type: spacer }")?.message, "source is missing required key 'script'")
    }

    func testInvalidTemplateIsReportedWithLine() {
        let yaml = """
        name: a
        layout:
          type: text
          value: "CPU {{ cpu.percent | wobble }}"
        """
        let e = failure(yaml)
        XCTAssertEqual(e?.line, 4)
        XCTAssertTrue(e?.message.contains("unknown filter 'wobble'") == true)
        XCTAssertTrue(failure("name: a\nlayout: { type: bar, value: \"{{ a\" }")?.message.contains("invalid template") == true)
        XCTAssertTrue(failure("name: a\nlayout: { type: text, value: x, color: \"{{ 1 + }}\" }")?.message.contains("invalid template") == true)
    }

    func testZStackGaugeImage() throws {
        let yaml = """
        name: a
        theme: light
        accent: "#112233"
        layout:
          type: zstack
          alignment: bottom-trailing
          children:
            - { type: gauge, value: "{{ cpu }}", max: 200, size: 80, line_width: 8, color: accent, label: "{{ cpu }}%" }
            - { type: image, path: "icons/{{ name }}.png", fit: fill, radius: 6, width: 24 }
        """
        let w = try WidgetParser.parse(yaml: yaml)
        XCTAssertEqual(w.theme, .light)
        XCTAssertEqual(w.accent, FixedColor("#112233"))
        guard case .zstack(let z) = w.layout.kind else { return XCTFail() }
        XCTAssertEqual(z.alignment, .bottomTrailing)
        XCTAssertEqual(z.children[0].kind, .gauge(GaugeSpec(value: "{{ cpu }}", max: 200, size: 80, lineWidth: 8,
                                                          color: .fixed(.accent), label: "{{ cpu }}%")))
        XCTAssertEqual(z.children[1].kind, .image(ImageSpec(path: "icons/{{ name }}.png", fit: .fill, radius: 6)))
        XCTAssertEqual(z.children[1].style.width, 24)
    }

    func testImageTransitionAndDuration() throws {
        func image(_ extra: String) throws -> ImageSpec {
            let w = try WidgetParser.parse(yaml: "name: a\nlayout: { type: image, path: a.png\(extra) }")
            guard case .image(let spec) = w.layout.kind else { throw XCTSkip("not an image") }
            return spec
        }
        let d = try image("")
        XCTAssertEqual(d.transition, .fade)
        XCTAssertEqual(d.duration, 0.6)
        let s = try image(", transition: slide, duration: 1.5")
        XCTAssertEqual(s.transition, .slide)
        XCTAssertEqual(s.duration, 1.5)
        XCTAssertEqual(try image(", transition: none").transition, .none)
        XCTAssertThrowsError(try image(", transition: spin")) { XCTAssertTrue("\($0)".contains("transition")) }
        XCTAssertThrowsError(try image(", duration: 0")) { XCTAssertTrue("\($0)".contains("duration")) }
        XCTAssertThrowsError(try image(", duration: fast"))
    }

    func testNewComponentDefaultsAndFontDesignInherit() throws {
        let w = try WidgetParser.parse(yaml: "name: a\nlayout: { type: gauge, value: \"5\" }")
        XCTAssertEqual(w.layout.kind, .gauge(GaugeSpec(value: "5")))
        let t = try WidgetParser.parse(yaml: "name: a\nlayout: { type: text, value: x, font: { size: 20 } }")
        guard case .text(let text) = t.layout.kind else { return XCTFail() }
        XCTAssertNil(text.font.design, "no design in the file means: use the global one")
        XCTAssertNil(t.theme)
        XCTAssertNil(t.accent)
    }

    func testNewComponentErrors() {
        XCTAssertEqual(failure("name: a\nlayout: { type: gauge }")?.message, "gauge is missing required key 'value'")
        XCTAssertEqual(failure("name: a\nlayout: { type: image }")?.message, "image is missing required key 'path'")
        XCTAssertTrue(failure("name: a\nlayout: { type: gauge, value: \"1\", size: 20, line_width: 15 }")?.message.contains("too large") == true)
        XCTAssertNotNil(failure("name: a\nlayout: { type: gauge, value: \"1\", max: 0 }"))
        XCTAssertTrue(failure("name: a\nlayout: { type: zstack, alignment: middle }")?.message.contains("invalid alignment") == true)
        XCTAssertTrue(failure("name: a\nlayout: { type: image, path: x.png, fit: stretch }")?.message.contains("invalid fit") == true)
        XCTAssertTrue(failure("name: a\ntheme: sepia\nlayout: { type: spacer }")?.message.contains("invalid theme") == true)
        XCTAssertTrue(failure("name: a\naccent: red\nlayout: { type: spacer }")?.message.contains("invalid accent") == true)
        XCTAssertTrue(failure("name: a\nlayout: { type: gauge, value: \"{{ x\" }")?.message.contains("invalid template") == true)
    }

    func testParseFileMissing() {
        let url = URL(fileURLWithPath: "/nonexistent/x.yaml")
        XCTAssertThrowsError(try WidgetParser.parse(file: url))
    }
}
