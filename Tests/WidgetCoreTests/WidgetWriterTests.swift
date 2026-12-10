import XCTest
@testable import WidgetCore

final class WidgetWriterTests: XCTestCase {
    private func assertRoundTrip(_ definition: WidgetDefinition, _ label: String = "",
                                 file: StaticString = #filePath, line: UInt = #line) throws {
        let yaml = try WidgetWriter.yaml(for: definition)
        do {
            let parsed = try WidgetParser.parse(yaml: yaml)
            XCTAssertEqual(parsed, definition, "\(label)\n\(yaml)", file: file, line: line)
        } catch {
            XCTFail("\(label): \(error)\n\(yaml)", file: file, line: line)
        }
    }

    private func widget(_ layout: LayoutNode) -> WidgetDefinition {
        WidgetDefinition(name: "test", layout: layout)
    }

    func testEveryShippedWidgetSurvivesARoundTrip() throws {
        let examples = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples")
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: examples, includingPropertiesForKeys: nil))
        let files = enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "yaml" }
        XCTAssertGreaterThanOrEqual(files.count, 15)
        for file in files {
            try assertRoundTrip(try WidgetParser.parse(file: file), file.lastPathComponent)
        }
    }

    func testAMinimalWidgetStaysShort() throws {
        let yaml = try WidgetWriter.yaml(for: widget(LayoutNode(.text(TextSpec(value: "Hello")))))
        XCTAssertEqual(yaml, """
        name: test
        position: top-left
        layout:
          type: text
          value: Hello

        """)
    }

    func testWidgetSettings() throws {
        var w = widget(LayoutNode(.spacer(minLength: 4)))
        w.position = .bottomCenter
        w.offset = Offset(x: -12.5, y: -24)
        w.display = .index(1)
        w.clickThrough = true
        w.theme = .dark
        w.accent = FixedColor("#FF8800")
        w.source = SourceSpec(script: "./scripts/my script.sh", interval: 90, timeout: 0.75, format: .lines)
        try assertRoundTrip(w)
        w.display = .named("Studio Display: left")
        try assertRoundTrip(w)
    }

    func testDurations() throws {
        for interval in [0.5, 0.501, 1, 1.5, 2.0004, 59, 60, 90, 3600, 5400, 86400] {
            var w = widget(LayoutNode(.spacer(minLength: nil)))
            w.source = SourceSpec(script: "./a.sh", interval: interval, timeout: interval)
            try assertRoundTrip(w, "\(interval)")
        }
    }

    func testTextThatYAMLCouldMisread() throws {
        let values = ["", " ", "true", "No", "null", "~", "123", "1.5", "0x1F", "key: value", "# not a comment",
                      "- item", "[a]", "{b}", "{{ a > 1 ? 'x' : \"y\" }}", "line one\nline two", "tab\there",
                      "back\\slash", "caffè ☕️ 🎉", " padded ", "*star", "&amp", "%", "@", "|", ">", "2026-12-10",
                      String(repeating: "long words ", count: 30)]
        for value in values {
            try assertRoundTrip(widget(LayoutNode(.text(TextSpec(value: value)))), value.debugDescription)
        }
    }

    func testEveryComponentWithNonDefaultValues() throws {
        let color = ColorValue.fixed(.rgba(red: 1, green: 0, blue: 0, alpha: 1))
        let nodes: [LayoutNode] = [
            LayoutNode(.text(TextSpec(value: "a", font: FontSpec(size: 20, weight: .bold, design: .rounded),
                                      color: .fixed(.secondary), lineLimit: 2))),
            LayoutNode(.icon(IconSpec(name: "cpu", size: 30, weight: .light, color: .fixed(.accent)))),
            LayoutNode(.image(ImageSpec(path: "images/a.jpg", fit: .fill, radius: 8, transition: .slide, duration: 1.2))),
            LayoutNode(.bar(BarSpec(value: "{{ a }}", max: 1, height: 10, color: color))),
            LayoutNode(.gauge(GaugeSpec(value: "{{ a }}", max: 10, size: 80, lineWidth: 9,
                                        color: .template("{{ c }}"), label: "{{ a }}%"))),
            LayoutNode(.sparkline(SparklineSpec(value: "{{ a }}", points: 60, min: 0, max: 100, color: color,
                                                lineWidth: 2, fill: true))),
            LayoutNode(.sparkline(SparklineSpec(values: "{{ history }}"))),
            LayoutNode(.list(ListSpec(items: "{{ events }}", limit: 3, spacing: 0,
                                      item: LayoutNode(.text(TextSpec(value: "{{ item }}")))))),
            LayoutNode(.button(ButtonSpec(label: "Go", icon: "play", help: "Start", size: 18, color: color,
                                          look: .plain,
                                          action: .runScript(path: "./scripts/go.sh", args: ["-n", "5", "a b"], timeout: 30),
                                          optimistic: ["playing": "{{ !playing }}", "count": "0"]))),
            LayoutNode(.button(ButtonSpec(label: "Web", action: .openURL("https://example.com/?q={{ q }}")))),
            LayoutNode(.button(ButtonSpec(label: "App", action: .openApp("com.apple.iCal")))),
            LayoutNode(.button(ButtonSpec(label: "File", action: .openPath("~/Documents/My notes.txt")))),
            LayoutNode(.button(ButtonSpec(label: "Reload", action: .refresh))),
            LayoutNode(.spacer(minLength: nil)),
        ]
        try assertRoundTrip(widget(LayoutNode(.vstack(StackSpec(spacing: 4, alignment: .leading, children: nodes)))))
        try assertRoundTrip(widget(LayoutNode(.hstack(StackSpec(alignment: .bottom, children: nodes)))))
        try assertRoundTrip(widget(LayoutNode(.zstack(ZStackSpec(alignment: .topTrailing, children: nodes)))))
    }

    func testEmptyContainers() throws {
        try assertRoundTrip(widget(LayoutNode(.vstack(StackSpec(children: [])))))
        try assertRoundTrip(widget(LayoutNode(.zstack(ZStackSpec(children: [])))))
    }

    func testStyle() throws {
        let paddings = [Insets(all: 8), Insets(top: 4, leading: 12, bottom: 4, trailing: 12),
                        Insets(top: 1, leading: 2, bottom: 3, trailing: 4)]
        for padding in paddings {
            let style = Style(
                padding: padding,
                background: BackgroundSpec(
                    material: .popover, color: .fixed(.rgba(red: 0, green: 0, blue: 0, alpha: 0)),
                    gradient: GradientSpec(colors: [.fixed(.primary), .template("{{ c }}")], angle: 45), radius: 14),
                width: 200, height: 100.5, opacity: 0.8,
                shadow: ShadowSpec(color: .fixed(.accent), radius: 10, x: -2, y: 3))
            try assertRoundTrip(widget(LayoutNode(.text(TextSpec(value: "a")), style: style)))
        }
    }

    func testDefaultShadowAndEmptyBackground() throws {
        let style = Style(background: BackgroundSpec(), shadow: ShadowSpec())
        try assertRoundTrip(widget(LayoutNode(.text(TextSpec(value: "a")), style: style)))
    }

    func testHexColorsKeepTheirValue() throws {
        for hex in ["#000000", "#FFFFFF", "#4ADE80", "#12345678", "#00000001", "#FFFFFFFE"] {
            let color = ColorValue.fixed(try XCTUnwrap(FixedColor(hex)))
            try assertRoundTrip(widget(LayoutNode(.text(TextSpec(value: "a", color: color)))), hex)
        }
    }
}
