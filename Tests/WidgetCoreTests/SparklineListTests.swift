import XCTest
@testable import WidgetCore

final class SparklineListTests: XCTestCase {
    private func widget(_ node: String) -> String {
        "name: t\nlayout:\n  type: vstack\n  children:\n    - \(node)\n"
    }

    private func parseNode(_ node: String) throws -> LayoutNode {
        let w = try WidgetParser.parse(yaml: widget(node))
        guard case .vstack(let s) = w.layout.kind else { throw XCTSkip("not a stack") }
        return s.children[0]
    }

    private func error(_ node: String) -> String? {
        do { _ = try WidgetParser.parse(yaml: widget(node)); return nil } catch { return "\(error)" }
    }

    // MARK: sparkline

    func testSparklineFromAListInTheData() throws {
        let node = try parseNode("{ type: sparkline, values: \"{{ history }}\", min: 0, max: 100, color: accent, line_width: 2, fill: true, width: 140, height: 30 }")
        XCTAssertEqual(node.kind, .sparkline(SparklineSpec(values: "{{ history }}", min: 0, max: 100,
                                                           color: .fixed(.accent), lineWidth: 2, fill: true)))
        XCTAssertEqual(node.style.width, 140)
    }

    func testSparklineFromOneNumberRemembersPoints() throws {
        let node = try parseNode("{ type: sparkline, value: \"{{ cpu.percent }}\", points: 60 }")
        XCTAssertEqual(node.kind, .sparkline(SparklineSpec(value: "{{ cpu.percent }}", points: 60)))
        XCTAssertEqual(try parseNode("{ type: sparkline, value: \"{{ x }}\" }").kind,
                       .sparkline(SparklineSpec(value: "{{ x }}", points: 30)), "30 points by default")
    }

    func testSparklineErrors() {
        XCTAssertTrue(error("{ type: sparkline }")?.contains("needs 'values'") ?? false)
        XCTAssertTrue(error("{ type: sparkline, values: \"{{ a }}\", value: \"{{ b }}\" }")?.contains("not both") ?? false)
        XCTAssertTrue(error("{ type: sparkline, value: \"{{ a }}\", points: 1 }")?.contains("points must be at least 2") ?? false)
        XCTAssertTrue(error("{ type: sparkline, value: \"{{ a }}\", points: 501 }")?.contains("at most 500") ?? false)
        XCTAssertTrue(error("{ type: sparkline, values: \"{{ a }}\", points: 10 }")?.contains("points only applies") ?? false)
        XCTAssertTrue(error("{ type: sparkline, value: \"{{ a }}\", min: 5, max: 5 }")?.contains("max must be greater than min") ?? false)
        XCTAssertTrue(error("{ type: sparkline, value: \"{{ a \" }")?.contains("invalid template") ?? false)
        XCTAssertTrue(error("{ type: sparkline, value: x, colour: red }")?.contains("colour") ?? false)
    }

    func testSeriesAreCollectedFromTheWholeTree() throws {
        let yaml = """
        name: t
        layout:
          type: vstack
          children:
            - { type: sparkline, value: "{{ cpu }}", points: 20 }
            - type: hstack
              children:
                - { type: sparkline, value: "{{ cpu }}", points: 40 }
                - { type: sparkline, value: "{{ mem }}" }
                - { type: sparkline, values: "{{ other }}" }
            - type: list
              items: "{{ rows }}"
              item: { type: sparkline, value: "{{ net }}", points: 10 }
        """
        XCTAssertEqual(try WidgetParser.parse(yaml: yaml).layout.sparklineSeries, ["{{ cpu }}": 40, "{{ mem }}": 30, "{{ net }}": 10])
    }

    func testNumbersAreReadFromAListAndSkipText() {
        let list = TemplateValue.array([.number(1), .string("2.5"), .string("x"), .null, .number(4)])
        XCTAssertEqual(list.numbers, [1, 2.5, 4])
        XCTAssertEqual(TemplateValue.string("nope").numbers, [])
    }

    // MARK: list

    func testListParsesItsItemLayoutAndDefaults() throws {
        let node = try parseNode("""
        { type: list, items: "{{ events }}", item: { type: text, value: "{{ item.title }}" } }
        """)
        XCTAssertEqual(node.kind, .list(ListSpec(items: "{{ events }}", limit: 10,
                                                 item: LayoutNode(.text(TextSpec(value: "{{ item.title }}"))))))
        let custom = try parseNode("""
        { type: list, items: "{{ lines }}", limit: 4, spacing: 2, item: { type: text, value: "{{ item }}" } }
        """)
        guard case .list(let spec) = custom.kind else { return XCTFail() }
        XCTAssertEqual(spec.limit, 4)
        XCTAssertEqual(spec.spacing, 2)
    }

    func testListErrors() {
        XCTAssertTrue(error("{ type: list, item: { type: text, value: x } }")?.contains("missing required key 'items'") ?? false)
        XCTAssertTrue(error("{ type: list, items: \"{{ a }}\" }")?.contains("missing required key 'item'") ?? false)
        XCTAssertTrue(error("{ type: list, items: \"{{ a }}\", limit: 0, item: { type: text, value: x } }")?.contains("limit must be at least 1") ?? false)
        XCTAssertTrue(error("{ type: list, items: \"{{ a }}\", item: { type: nope } }")?.contains("unknown component type 'nope'") ?? false)
        XCTAssertTrue(error("{ type: list, items: \"{{ a }}\", item: { type: text, value: \"{{ b \" } }")?.contains("invalid template") ?? false)
    }

    func testUnknownComponentMessageListsTheNewOnes() {
        let message = error("{ type: chart }") ?? ""
        XCTAssertTrue(message.contains("sparkline") && message.contains("list"), message)
    }

    func testButtonsInsideAListCountForClickThrough() throws {
        let yaml = """
        name: t
        click_through: true
        layout:
          type: list
          items: "{{ rows }}"
          item: { type: button, label: Go, action: { refresh: true } }
        """
        XCTAssertThrowsError(try WidgetParser.parse(yaml: yaml)) { XCTAssertTrue("\($0)".contains("click_through must be false")) }
    }

    // MARK: entries and scope

    func testListShowsAtMostLimitEntriesAndNothingForOtherValues() {
        let rows = TemplateValue.array((1...5).map { .number(Double($0)) })
        XCTAssertEqual(rows.listEntries(limit: 3), [.number(1), .number(2), .number(3)])
        XCTAssertEqual(rows.listEntries(limit: 50).count, 5)
        XCTAssertEqual(TemplateValue.string("x").listEntries(limit: 3), [])
        XCTAssertEqual(TemplateValue.null.listEntries(limit: 3), [])
    }

    func testAnEntrySeesItsItemIndexAndNumberOnTopOfTheData() throws {
        let data = TemplateValue.object(["title": .string("Today"), "rows": .array([])])
        let scoped = data.adding(["item": .object(["name": .string("Ada")]), "index": .number(0), "number": .number(1)])
        let template = try Template.parse("{{ number }}. {{ item.name }} ({{ title }}, #{{ index }})")
        XCTAssertEqual(template.render(scoped), "1. Ada (Today, #0)")
        XCTAssertEqual(data.lookup([.key("item")]), .null, "the data itself is not changed")
    }

    func testAStringEntryIsTheItemItself() throws {
        let scoped = TemplateValue.object([:]).adding(["item": .string("line one")])
        XCTAssertEqual(try Template.parse("- {{ item }}").render(scoped), "- line one")
    }
}
