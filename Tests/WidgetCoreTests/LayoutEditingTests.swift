import XCTest
@testable import WidgetCore

final class LayoutEditingTests: XCTestCase {
    private func text(_ value: String) -> LayoutNode { LayoutNode(.text(TextSpec(value: value))) }

    private func column(_ children: [LayoutNode]) -> LayoutNode { LayoutNode(.vstack(StackSpec(children: children))) }

    private func values(_ node: LayoutNode) -> [String] {
        node.children.map { if case .text(let s) = $0.kind { return s.value } else { return ElementType(of: $0).rawValue } }
    }

    func testNodeAtPath() {
        let layout = column([text("a"), column([text("b")])])
        XCTAssertEqual(layout.node(at: [1, 0]), text("b"))
        XCTAssertNil(layout.node(at: [2]))
        XCTAssertNil(layout.node(at: [0, 0]))
        XCTAssertEqual(layout.outline.map(\.path), [[], [0], [1], [1, 0]])
    }

    func testInsertGoesInsideAContainerOrAfterAnElement() {
        var layout = column([text("a"), text("c")])
        XCTAssertEqual(layout.insert(text("d"), at: []), [2])
        XCTAssertEqual(layout.insert(text("b"), at: [0]), [1])
        XCTAssertEqual(values(layout), ["a", "b", "c", "d"])
    }

    func testInsertNextToALoneElementMakesAColumnThatKeepsThePanel() {
        var layout = LayoutNode(.text(TextSpec(value: "a")), style: Style(padding: Insets(all: 9)))
        XCTAssertEqual(layout.insert(text("b"), at: []), [1])
        XCTAssertEqual(values(layout), ["a", "b"])
        XCTAssertEqual(layout.style.padding, Insets(all: 9))
        XCTAssertEqual(layout.node(at: [0])?.style, Style())
    }

    func testInsertNextToAListItemWrapsTheItem() {
        var layout = LayoutNode(.list(ListSpec(items: "{{ a }}", item: text("a"))))
        XCTAssertEqual(layout.insert(text("b"), at: [0]), [0, 1])
        XCTAssertEqual(values(layout.node(at: [0]) ?? text("")), ["a", "b"])
    }

    func testRemove() {
        var layout = column([text("a"), text("b")])
        XCTAssertEqual(layout.remove(at: [1]), [0])
        XCTAssertEqual(layout.remove(at: [0]), [])
        XCTAssertEqual(values(layout), [])
    }

    func testTheWholeLayoutAndAListItemCannotBeRemoved() {
        let list = LayoutNode(.list(ListSpec(items: "{{ a }}", item: text("a"))))
        let layout = column([list])
        XCTAssertFalse(layout.canRemove(at: []))
        XCTAssertFalse(layout.canRemove(at: [0, 0]))
        XCTAssertTrue(layout.canRemove(at: [0]))
    }

    func testMove() {
        var layout = column([text("a"), text("b"), text("c")])
        XCTAssertEqual(layout.move(at: [0], by: 1), [1])
        XCTAssertEqual(values(layout), ["b", "a", "c"])
        XCTAssertFalse(layout.canMove(at: [0], by: -1))
        XCTAssertFalse(layout.canMove(at: [2], by: 1))
        XCTAssertEqual(layout.move(at: [2], by: 1), [2])
    }

    /// Whatever the editor can add must make a file the engine accepts.
    func testEveryNewElementMakesAValidWidget() throws {
        for source in [nil] + DataCatalog.all.map(Optional.some) {
            for type in ElementType.allCases where type.isAvailable(with: source) {
                let element = type.make(with: source)
                XCTAssertEqual(ElementType(of: element), type)
                let definition = WidgetDefinition(name: "a", source: source?.sourceSpec, layout: column([element]))
                let yaml = try WidgetWriter.yaml(for: definition)
                XCTAssertEqual(try WidgetParser.parse(yaml: yaml), definition, "\(source?.id ?? "-") \(type)\n\(yaml)")
            }
        }
    }

    func testEveryDataActionCanBeInstalled() throws {
        for source in DataCatalog.all {
            for action in source.actions {
                XCTAssertTrue(source.controlScripts.contains(action.script), "\(source.id): \(action.script)")
                XCTAssertNoThrow(try source.scriptText(action.script))
            }
        }
    }
}
