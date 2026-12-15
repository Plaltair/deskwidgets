import XCTest
@testable import WidgetCore

final class ShapeRotationTests: XCTestCase {
    private func widget(_ node: String) -> String {
        "name: t\nlayout:\n  type: zstack\n  children:\n    - \(node)\n"
    }

    private func parseNode(_ node: String) throws -> LayoutNode {
        let w = try WidgetParser.parse(yaml: widget(node))
        guard case .zstack(let s) = w.layout.kind else { throw XCTSkip("not a zstack") }
        return s.children[0]
    }

    private func error(_ node: String) -> String? {
        do { _ = try WidgetParser.parse(yaml: widget(node)); return nil } catch { return "\(error)" }
    }

    // MARK: shape

    func testShapeKeys() throws {
        let node = try parseNode("{ type: shape, shape: capsule, fill: \"#FF9F0A\", stroke: white, line_width: 2, width: 40, height: 10 }")
        XCTAssertEqual(node.kind, .shape(ShapeSpec(shape: .capsule, fill: .fixed(FixedColor("#FF9F0A")!),
                                                   stroke: .fixed(FixedColor("white")!), lineWidth: 2)))
        XCTAssertEqual(node.style.width, 40)
    }

    func testShapeDefaultsToARectangle() throws {
        XCTAssertEqual(try parseNode("{ type: shape, radius: 6 }").kind, .shape(ShapeSpec(radius: 6)))
    }

    func testShapeMistakes() {
        XCTAssertTrue(error("{ type: shape, shape: star }")?.contains("invalid shape 'star'") == true)
        XCTAssertTrue(error("{ type: shape, shape: circle, radius: 4 }")?.contains("radius only applies to a rect") == true)
        XCTAssertTrue(error("{ type: shape, fil: red }")?.contains("unknown key 'fil'") == true)
        XCTAssertTrue(error("{ type: shape, fill: red }")?.contains("invalid fill 'red'") == true)
    }

    func testShapeColorMayFollowTheData() throws {
        XCTAssertNil(error("{ type: shape, fill: \"{{ today == 3 ? 'accent' : 'clear' }}\" }"))
    }

    // MARK: rotate

    func testRotateByAnAngleOrByTheClock() throws {
        XCTAssertEqual(try parseNode("{ type: text, value: x, rotate: { angle: 45 } }").style.rotate, RotationSpec(angle: "45"))
        XCTAssertEqual(try parseNode("{ type: text, value: x, rotate: { angle: \"{{ heading }}\" } }").style.rotate,
                       RotationSpec(angle: "{{ heading }}"))
        XCTAssertEqual(try parseNode("{ type: text, value: x, rotate: { clock: second, timezone: Europe/Rome } }").style.rotate,
                       RotationSpec(clock: .second, timezone: "Europe/Rome"))
    }

    func testRotateMistakes() {
        XCTAssertTrue(error("{ type: text, value: x, rotate: { angle: 1, clock: hour } }")?.contains("either 'angle' or 'clock'") == true)
        XCTAssertTrue(error("{ type: text, value: x, rotate: {} }")?.contains("rotate needs 'angle'") == true)
        XCTAssertTrue(error("{ type: text, value: x, rotate: { clock: day } }")?.contains("invalid rotate.clock 'day'") == true)
        XCTAssertTrue(error("{ type: text, value: x, rotate: { angle: 3, timezone: Europe/Rome } }")?.contains("timezone only applies with 'clock'") == true)
        XCTAssertTrue(error("{ type: text, value: x, rotate: { clock: hour, timezone: Mars/Base } }")?.contains("unknown time zone 'Mars/Base'") == true)
        XCTAssertTrue(error("{ type: text, value: x, rotate: { angle: \"{{ a + b }}\" } }")?.contains("invalid template in rotate.angle") == true)
    }

    func testEverythingTheEditorCanAddSurvivesAWriteAndRead() throws {
        let shapes = [ShapeSpec(shape: .circle, fill: .fixed(.accent)),
                      ShapeSpec(shape: .rect, fill: .fixed(.secondary), stroke: .fixed(.primary), lineWidth: 2.5, radius: 8),
                      ShapeSpec(shape: .capsule, stroke: .template("{{ c }}"))]
        for spec in shapes {
            var style = Style(width: 30, height: 12)
            style.rotate = RotationSpec(clock: .minute, timezone: "Europe/London")
            let definition = WidgetDefinition(name: "t", layout: LayoutNode(.shape(spec), style: style))
            let parsed = try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: definition))
            XCTAssertEqual(parsed, definition)
        }
        var turned = Style()
        turned.rotate = RotationSpec(angle: "{{ heading }}")
        let definition = WidgetDefinition(name: "t", layout: LayoutNode(.text(TextSpec(value: "N")), style: turned))
        XCTAssertEqual(try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: definition)), definition)
    }

    func testTheEditorOffersAShape() {
        let node = ElementType.shape.make(with: nil)
        XCTAssertEqual(ElementType(of: node), .shape)
        XCTAssertEqual(node.style.width, 40)
    }

    // MARK: clock angles

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    func testClockAnglesAtKnownTimes() {
        let utc = TimeZone(identifier: "UTC")!
        let t = date("2026-12-15T10:10:30Z")
        XCTAssertEqual(RotationSpec.clockAngle(.hour, at: t, in: utc), (10 + 10.0 / 60 + 30.0 / 3600) * 30, accuracy: 1e-9)
        XCTAssertEqual(RotationSpec.clockAngle(.minute, at: t, in: utc), (10 + 0.5) * 6, accuracy: 1e-9)
        XCTAssertEqual(RotationSpec.clockAngle(.second, at: t, in: utc), 180)
        // midnight and noon are both at the top
        XCTAssertEqual(RotationSpec.clockAngle(.hour, at: date("2026-12-15T00:00:00Z"), in: utc), 0)
        XCTAssertEqual(RotationSpec.clockAngle(.hour, at: date("2026-12-15T12:00:00Z"), in: utc), 0)
        XCTAssertEqual(RotationSpec.clockAngle(.hour, at: date("2026-12-15T15:00:00Z"), in: utc), 90)
    }

    func testClockAngleFollowsTheTimeZone() {
        let t = date("2026-12-15T12:00:00Z")
        XCTAssertEqual(RotationSpec.clockAngle(.hour, at: t, in: TimeZone(identifier: "Asia/Kolkata")!), 165, accuracy: 1e-9)   // 17:30 there
        XCTAssertEqual(RotationSpec.clockAngle(.hour, at: t, in: TimeZone(identifier: "Europe/London")!), 0)
    }

    // MARK: the example

    func testTheAnalogClockNeedsNoScriptAndNothingSpecial() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples/widgets/analog-clock.yaml")
        let definition = try WidgetParser.parse(file: file)
        XCTAssertNil(definition.source, "a clock face is drawn from shapes and the time of the Mac, not from a script")
        var kinds = Set<String>(), clockHands = Set<ClockHand>()
        func walk(_ node: LayoutNode) {
            if let hand = node.style.rotate?.clock { clockHands.insert(hand) }
            switch node.kind {
            case .zstack(let s): kinds.insert("zstack"); s.children.forEach(walk)
            case .vstack(let s): kinds.insert("vstack"); s.children.forEach(walk)
            case .list(let s): kinds.insert("list"); walk(s.item)
            case .shape: kinds.insert("shape")
            case .text: kinds.insert("text")
            default: kinds.insert("other")
            }
        }
        walk(definition.layout)
        XCTAssertEqual(kinds, ["zstack", "vstack", "shape", "text", "list"])
        XCTAssertEqual(clockHands, [.hour, .minute, .second])
    }

    // MARK: range, direction, times, visible

    func testListRepeatsWithARangeAndNoData() throws {
        let node = try parseNode("{ type: list, range: 12, direction: layers, item: { type: text, value: \"{{ number }}\" } }")
        XCTAssertEqual(node.kind, .list(ListSpec(items: "", range: 12, direction: .layers,
                                                 item: LayoutNode(.text(TextSpec(value: "{{ number }}"))))))
    }

    func testListRangeMistakes() {
        let item = "item: { type: text, value: x }"
        XCTAssertTrue(error("{ type: list, items: \"{{ a }}\", range: 3, \(item) }")?.contains("either 'items'") == true)
        XCTAssertTrue(error("{ type: list, \(item) }")?.contains("missing required key 'items'") == true)
        XCTAssertTrue(error("{ type: list, range: 0, \(item) }")?.contains("range must be at least 1") == true)
        XCTAssertTrue(error("{ type: list, range: 500, \(item) }")?.contains("range must be at most 120") == true)
        XCTAssertTrue(error("{ type: list, range: 4, limit: 2, \(item) }")?.contains("limit does not apply with range") == true)
        XCTAssertTrue(error("{ type: list, range: 4, direction: diagonal, \(item) }")?.contains("invalid direction 'diagonal'") == true)
    }

    func testTimesTurnsAPositionIntoDegrees() throws {
        let data = TemplateValue(json: ["i": 7, "s": "5"])
        func run(_ expr: String) throws -> String { try Template.parse("{{ \(expr) }}").render(data) }
        XCTAssertEqual(try run("i | times(30)"), "210")
        XCTAssertEqual(try run("i | times(-30)"), "-210")
        XCTAssertEqual(try run("s | times(0.5)"), "2.5")
        XCTAssertEqual(try run("missing | times(2)"), "")
        XCTAssertNotNil(error("{ type: text, value: \"{{ a | times }}\" }"), "times needs a factor")
    }

    func testVisibleFollowsTheData() throws {
        let node = try parseNode("{ type: text, value: x, visible: \"{{ row[0] }}\" }")
        XCTAssertEqual(node.style.visible, "{{ row[0] }}")
        let shown = TemplateValue(json: ["row": ["3", ""]]), hidden = TemplateValue(json: ["row": ["", ""]])
        XCTAssertTrue(OptimisticValue.evaluate("{{ row[0] }}", in: shown).isTruthy)
        XCTAssertFalse(OptimisticValue.evaluate("{{ row[0] }}", in: hidden).isTruthy)
        XCTAssertNotNil(error("{ type: text, value: x, visible: \"{{ a + b }}\" }"))
    }

    func testRangeAndVisibleSurviveAWriteAndRead() throws {
        var style = Style(); style.visible = "{{ show }}"
        let list = ListSpec(items: "", range: 60, direction: .layers,
                            item: LayoutNode(.shape(ShapeSpec()), style: Style(width: 1, height: 4)))
        let definition = WidgetDefinition(name: "t", layout: LayoutNode(.list(list), style: style))
        XCTAssertEqual(try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: definition)), definition)
    }
}

final class MacVariableTests: XCTestCase {
    private func layout(_ node: String) throws -> LayoutNode {
        try WidgetParser.parse(yaml: "name: t\nlayout: \(node)\n").layout
    }

    func testTheLayoutKnowsWhichVariablesItReads() throws {
        XCTAssertEqual(try layout("{ type: text, value: \"{{ mac.time | date('HH:mm') }}\" }").macVariables, [.time])
        XCTAssertEqual(try layout("{ type: text, value: \"{{ mac.time_seconds | date('ss') }}\", color: \"{{ mac.time ? 'red' : 'accent' }}\" }").macVariables,
                       [.time, .timeSeconds])
        XCTAssertEqual(try layout("{ type: vstack, children: [ { type: shape, fill: \"{{ mac.time }}\" } ] }").macVariables, [.time])
        XCTAssertEqual(try layout("{ type: text, value: \"{{ cpu.mac }}\" }").macVariables, [], "only the name `mac` at the start counts")
        XCTAssertEqual(try layout("{ type: text, value: hello }").macVariables, [])
    }

    func testTheVariablesAreFoundEverywhereATemplateCanBe() throws {
        let nodes = [
            "{ type: text, value: x, visible: \"{{ mac.time }}\" }",
            "{ type: text, value: x, rotate: { angle: \"{{ mac.time }}\" } }",
            "{ type: text, value: x, background: { color: \"{{ mac.time }}\" } }",
            "{ type: icon, name: \"{{ mac.time }}\" }",
            "{ type: list, range: 2, item: { type: text, value: \"{{ mac.time }}\" } }",
        ]
        for node in nodes { XCTAssertEqual(try layout(node).macVariables, [.time], node) }
    }

    func testAnUnknownVariableIsAnErrorThatNamesTheOnesThereAre() {
        do {
            _ = try WidgetParser.parse(yaml: "name: t\nlayout: { type: text, value: \"{{ mac.cpu }}\" }\n")
            XCTFail("should be rejected")
        } catch {
            let message = "\(error)"
            XCTAssertTrue(message.contains("unknown variable 'mac.cpu'"), message)
            XCTAssertTrue(message.contains("mac.time_seconds"), message)
        }
    }

    func testTheDateFilterTakesATimeZone() throws {
        let data = TemplateValue(json: ["t": 1_800_000_000])
        func run(_ expr: String) throws -> String { try Template.parse("{{ \(expr) }}").render(data) }
        XCTAssertEqual(try run("t | date('HH:mm', 'UTC')"), "08:00")
        XCTAssertEqual(try run("t | date('HH:mm', 'America/New_York')"), "03:00")
        XCTAssertThrowsError(try Template.parse("{{ t | date('HH', 'Mars/Base') }}"))
        XCTAssertThrowsError(try Template.parse("{{ t | date }}"))
    }

    func testTheClockExampleNeedsNoScript() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples/widgets/clock.yaml")
        let definition = try WidgetParser.parse(file: file)
        XCTAssertNil(definition.source)
        XCTAssertEqual(definition.layout.macVariables, [.time], "hours and minutes: the light way to show a clock")
        XCTAssertTrue(definition.layout.followsTheClock)
    }

    // MARK: what the Variables window shows

    func testEveryVariableIsDescribedAndHasExamplesThatWork() throws {
        for variable in MacVariable.allCases {
            XCTAssertFalse(variable.title.isEmpty, variable.path)
            XCTAssertFalse(variable.summary.isEmpty, variable.path)
            XCTAssertFalse(variable.changes.isEmpty, variable.path)
            XCTAssertFalse(variable.symbol.isEmpty, variable.path)
            XCTAssertFalse(variable.examples.isEmpty, "\(variable.path) needs something to copy")
            for example in variable.examples {
                // a template the user pastes must be one the parser accepts, and must give something to read
                let widget = try WidgetParser.parse(yaml: "name: t\nlayout: { type: text, value: \"\(example.template)\" }\n")
                XCTAssertTrue(widget.layout.macVariables.contains(variable), example.template)
                // the ones that are not about time are read from the Mac: MacSystemTests renders those
                if variable.isTime { XCTAssertFalse(MacVariable.preview(example.template, at: Date()).isEmpty, example.template) }
            }
        }
    }

    func testNestedNamesAreCheckedToo() throws {
        func parse(_ template: String) throws -> WidgetDefinition {
            try WidgetParser.parse(yaml: "name: t\nlayout: { type: text, value: \"\(template)\" }\n")
        }
        XCTAssertEqual(try parse("{{ mac.battery.level }}").layout.macVariables, [.battery])
        XCTAssertEqual(try parse("{{ mac.battery }}").layout.macVariables, [.battery])
        XCTAssertEqual(try parse("{{ mac.sound.muted }}").layout.macVariables, [.sound])
        XCTAssertEqual(try parse("{{ mac.low_power }}").layout.macVariables, [.lowPower])
        XCTAssertThrowsError(try parse("{{ mac.battery.percent }}")) { error in
            let text = "\(error)"
            XCTAssertTrue(text.contains("unknown variable 'mac.battery.percent'"), text)
            XCTAssertTrue(text.contains("mac.battery.level"), "the message lists what is available: \(text)")
        }
        XCTAssertThrowsError(try parse("{{ mac.volume }}"))
    }

    func testOnlyTheSecondsVariableIsSaidToBeCostly() {
        XCTAssertEqual(MacVariable.allCases.filter { !$0.isCheap }, [.timeSeconds])
    }

    func testThePreviewIsWhatAWidgetWouldShow() {
        let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 13, minute: 5, second: 9))!
        XCTAssertEqual(MacVariable.preview("{{ mac.time | date('HH:mm') }}", at: noon), "13:05")
        XCTAssertEqual(MacVariable.preview("{{ mac.time_seconds | date('HH:mm:ss') }}", at: noon), "13:05:09")
        XCTAssertEqual(MacVariable.preview("{{ mac.hour < 18 ? 'afternoon' : 'evening' }}", at: noon), "afternoon")
        XCTAssertEqual(MacVariable.hour.template, "{{ mac.hour }}")
    }
}
