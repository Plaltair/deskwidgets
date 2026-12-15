@testable import WidgetCore
import XCTest

/// The guide for AI agents must not drift from the engine: its examples are validated here,
/// and the claims it makes about errors are checked against the real parser.
final class AgentGuideTests: XCTestCase {
    static let root = ExamplesTests.root
    private lazy var guide: String = {
        (try? String(contentsOf: Self.root.appendingPathComponent("docs/AGENT_GUIDE.md"), encoding: .utf8)) ?? ""
    }()

    private func widgetBlocks() -> [String] {
        var blocks: [String] = []
        var current: [String]?
        for line in guide.components(separatedBy: "\n") {
            if line.hasPrefix("```yaml widget") { current = [] }
            else if line.hasPrefix("```"), let done = current { blocks.append(done.joined(separator: "\n")); current = nil }
            else if current != nil { current?.append(line) }
        }
        return blocks
    }

    private func error(for yaml: String) -> String? {
        do { _ = try WidgetParser.parse(yaml: yaml); return nil } catch { return "\(error)" }
    }

    private func widget(layout: String, extra: String = "") -> String {
        "name: t\n\(extra)layout: \(layout)\n"
    }

    func testGuideIsPresent() {
        XCTAssertGreaterThan(guide.count, 1000)
    }

    func testEveryWidgetExampleInTheGuideIsValid() throws {
        let blocks = widgetBlocks()
        XCTAssertGreaterThanOrEqual(blocks.count, 6)
        var names = Set<String>()
        for block in blocks {
            let definition = try WidgetParser.parse(yaml: block)
            XCTAssertTrue(names.insert(definition.name).inserted, "duplicate example name \(definition.name)")
            XCTAssertEqual(SuspiciousPatternScanner.scan(block).count, 0)
        }
    }

    func testGuideCoversEveryAnchorComponentAndFilter() {
        for anchor in WidgetAnchor.allCases { XCTAssertTrue(guide.contains("`\(anchor.rawValue)`"), anchor.rawValue) }
        for type in ["vstack", "hstack", "zstack", "text", "icon", "bar", "gauge", "shape", "image", "sparkline", "list", "button", "spacer"] {
            XCTAssertTrue(guide.contains("| `\(type)` |"), "component \(type) missing")
        }
        for filter in ["round", "int", "default", "date", "upper", "lower", "trim", "truncate", "times"] {
            XCTAssertTrue(guide.contains(filter), "filter \(filter) missing")
        }
    }

    func testEveryComponentTypeTheGuideListsParses() throws {
        let layouts = [
            "{ type: vstack, children: [] }", "{ type: hstack, children: [] }", "{ type: zstack, children: [] }",
            "{ type: text, value: x }", "{ type: icon, name: sun.max }", "{ type: bar, value: 5 }",
            "{ type: gauge, value: 5 }", "{ type: shape, shape: circle, fill: accent, width: 8, height: 8, rotate: { clock: minute } }", "{ type: image, path: a.png }", "{ type: sparkline, value: \"{{ a }}\" }", "{ type: list, items: \"{{ a }}\", item: { type: text, value: x } }", "{ type: button, label: Go, action: { refresh: true } }", "{ type: spacer }",
        ]
        for layout in layouts { XCTAssertNil(error(for: widget(layout: layout)), layout) }
    }

    func testMaterialsListedInTheGuideAreAllAccepted() throws {
        let line = try XCTUnwrap(guide.components(separatedBy: "\n").first { $0.hasPrefix("- `background.material`:") })
        let list = try XCTUnwrap(line.components(separatedBy: ": ").dropFirst().first)
            .components(separatedBy: " **").first ?? ""
        let materials = list.components(separatedBy: "`").enumerated().filter { $0.offset % 2 == 1 }.flatMap { $0.element.split(separator: " ").map(String.init) }
        XCTAssertGreaterThan(materials.count, 10)
        for m in Set(materials) {
            XCTAssertNil(error(for: widget(layout: "{ type: text, value: x, background: { material: \(m) } }")), m)
        }
    }

    // MARK: Claims the guide makes about mistakes

    func testDocumentedMistakesAreReallyRejected() {
        XCTAssertTrue(error(for: widget(layout: "{ type: text, value: x }", extra: "position: bottom_right\n"))?
            .contains("invalid position 'bottom_right'") == true)
        XCTAssertTrue(error(for: widget(layout: "{ type: text, valu: x }"))?.contains("unknown key 'valu'") == true)
        XCTAssertTrue(error(for: widget(layout: "{ type: text, value: \"{{ a + b }}\" }"))?.contains("unexpected character '+'") == true)
        XCTAssertTrue(error(for: widget(layout: "{ type: text, value: \"{{ a | foo }}\" }"))?.contains("unknown filter 'foo'") == true)
        XCTAssertTrue(error(for: widget(layout: "{ type: text, value: x, color: red }"))?.contains("invalid color 'red'") == true)
        XCTAssertTrue(error(for: widget(layout: "{ type: bar, value: 5, max: \"{{ m }}\" }"))?.contains("max must be a number") == true)
    }

    func testRotationClaimsInTheGuideAreTrue() {
        for rotate in ["{ angle: 45 }", "{ angle: \"{{ heading }}\" }", "{ clock: hour }", "{ clock: minute }",
                       "{ clock: second, timezone: Europe/London }"] {
            XCTAssertNil(error(for: widget(layout: "{ type: text, value: x, rotate: \(rotate) }")), rotate)
        }
        XCTAssertNotNil(error(for: widget(layout: "{ type: text, value: x, rotate: { angle: 1, clock: hour } }")))
        XCTAssertNotNil(error(for: widget(layout: "{ type: text, value: x, rotate: { clock: day } }")))
    }

    func testRangeAndVisibleClaimsInTheGuideAreTrue() {
        let item = "item: { type: text, value: \"{{ number }}\" }"
        for direction in ["column", "row", "layers"] {
            XCTAssertNil(error(for: widget(layout: "{ type: list, range: 12, direction: \(direction), \(item) }")), direction)
        }
        XCTAssertNil(error(for: widget(layout: "{ type: list, range: 120, \(item) }")))
        XCTAssertNotNil(error(for: widget(layout: "{ type: list, range: 121, \(item) }")))
        XCTAssertNotNil(error(for: widget(layout: "{ type: list, range: 3, limit: 2, \(item) }")))
        XCTAssertNil(error(for: widget(layout: "{ type: text, value: x, visible: \"{{ w5[0] }}\" }")))
        XCTAssertNil(error(for: widget(layout: "{ type: text, value: x, rotate: { angle: \"{{ number | times(30) }}\" } }")))
    }

    func testMacVariablesTheGuideNamesExistAndNothingElseIsAccepted() {
        for variable in MacVariable.allCases {
            XCTAssertTrue(guide.contains("`\(variable.path)`"), "\(variable.path) missing from the guide")
            XCTAssertNil(error(for: widget(layout: "{ type: text, value: \"{{ \(variable.path) | date('HH:mm') }}\" }")), variable.path)
        }
        XCTAssertNil(error(for: widget(layout: "{ type: text, value: \"{{ mac.time | date('HH:mm', 'Asia/Tokyo') }}\" }")))
        XCTAssertTrue(error(for: widget(layout: "{ type: text, value: \"{{ mac.cpu }}\" }"))?.contains("unknown variable 'mac.cpu'") == true)
    }

    func testDocumentedTemplateSyntaxIsAccepted() {
        for expr in ["cpu.percent", "items[0]", "cpu['name']", "a > 1 ? 'x' : 'y'", "a ? 'x' : b ? 'y' : 'z'",
                     "(a | round(0)) == 3", "v | round(1)", "t | date('HH:mm') | default('--')", "a && !b || c",
                     "v | int", "s | upper | trim | truncate(5)", "s | lower", "n | times(30)", "n | times(-6)"] {
            XCTAssertNil(error(for: widget(layout: "{ type: text, value: \"{{ \(expr) }}\" }")), expr)
        }
    }

    func testTemplatesAreAllowedWhereTheGuideSaysAndNowhereElse() {
        for layout in ["{ type: text, value: \"{{ a }}\" }", "{ type: icon, name: \"{{ a }}\" }", "{ type: bar, value: \"{{ a }}\" }",
                       "{ type: gauge, value: \"{{ a }}\", label: \"{{ a }}\" }", "{ type: image, path: \"{{ a }}\" }",
                       "{ type: text, value: x, color: \"{{ a }}\" }"] {
            XCTAssertNil(error(for: widget(layout: layout)), layout)
        }
        for layout in ["{ type: text, value: x, width: \"{{ a }}\" }", "{ type: vstack, spacing: \"{{ a }}\", children: [] }"] {
            XCTAssertNotNil(error(for: widget(layout: layout)), layout)
        }
        XCTAssertNotNil(error(for: widget(layout: "{ type: text, value: x }", extra: "position: \"{{ a }}\"\n")))
    }

    func testButtonClaimsInTheGuideAreTrue() {
        // every action key and every look the guide lists is accepted
        for action in ["open_url: \"https://a.b\"", "open_app: Calendar", "open_path: \"~/x\"", "run_script: ./s.sh", "refresh: true"] {
            XCTAssertNil(error(for: widget(layout: "{ type: button, label: Go, action: { \(action) } }")), action)
            XCTAssertTrue(guide.contains(action.components(separatedBy: ":").first ?? ""), action)
        }
        for look in ["filled", "plain"] {
            XCTAssertNil(error(for: widget(layout: "{ type: button, label: Go, look: \(look), action: { refresh: true } }")), look)
        }
        // what the guide says cannot be done really cannot
        XCTAssertNotNil(error(for: widget(layout: "{ type: button, label: Go, action: { shell: ls } }")))
        XCTAssertNotNil(error(for: widget(layout: "{ type: button, label: Go, action: { open_url: \"file:///etc/passwd\" } }")))
        XCTAssertTrue(error(for: widget(layout: "{ type: button, label: Go, action: { refresh: true } }", extra: "click_through: true\n"))?
            .contains("click_through must be false") == true)
        XCTAssertTrue(error(for: widget(layout: "{ type: button, icon: play, action: { refresh: true } }"))?
            .contains("needs 'help'") == true)
        XCTAssertNil(error(for: widget(layout: "{ type: button, label: Go, action: { run_script: ./s.sh }, optimistic: { playing: \"{{ !playing }}\" } }")))
        XCTAssertTrue(error(for: widget(layout: "{ type: button, label: Go, action: { refresh: true }, optimistic: { a: 1 } }"))?
            .contains("only applies to a run_script action") == true)
        XCTAssertTrue(guide.contains("optimistic"))
    }

    func testComponentsTheGuideSaysDoNotExistAreRejected() {
        for type in ["list", "sparkline", "html"] {
            XCTAssertNotNil(error(for: widget(layout: "{ type: \(type) }")), type)
            XCTAssertTrue(guide.contains(type), "the guide should warn about \(type)")
        }
    }

    func testGuideExamplesFollowItsOwnOffsetRule() throws {
        for block in widgetBlocks() {
            let d = try WidgetParser.parse(yaml: block)
            switch d.position {
            case .bottomLeft, .bottomRight: XCTAssertLessThanOrEqual(d.offset.y, 0, d.name)
            default: break
            }
            switch d.position {
            case .topRight, .bottomRight: XCTAssertLessThanOrEqual(d.offset.x, 0, d.name)
            default: break
            }
        }
    }

    // MARK: Entry points

    func testLlmsTxtLinksExist() throws {
        let text = try String(contentsOf: Self.root.appendingPathComponent("llms.txt"), encoding: .utf8)
        let links = text.components(separatedBy: "](").dropFirst().compactMap { $0.components(separatedBy: ")").first }
        XCTAssertGreaterThanOrEqual(links.count, 5)
        for link in links {
            XCTAssertTrue(FileManager.default.fileExists(atPath: Self.root.appendingPathComponent(link).path), link)
        }
    }

    /// A new `MacVariable` must be described where people and agents look: the guide's table,
    /// the components page and the guide for scripts' templates. The Variables window builds itself from the enum.
    func testEveryGlobalVariableIsDocumented() throws {
        let components = try String(contentsOf: Self.root.appendingPathComponent("docs/components.md"), encoding: .utf8)
        let scripts = try String(contentsOf: Self.root.appendingPathComponent("docs/writing-scripts.md"), encoding: .utf8)
        for variable in MacVariable.allCases {
            XCTAssertTrue(guide.contains("| `\(variable.path)` |"), "\(variable.path) is missing from the table in docs/AGENT_GUIDE.md")
            XCTAssertTrue(components.contains("`\(variable.path)`"), "\(variable.path) is missing from docs/components.md")
            XCTAssertTrue(scripts.contains("`\(variable.path)`"), "\(variable.path) is missing from docs/writing-scripts.md")
        }
    }
}
