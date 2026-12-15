import XCTest
@testable import WidgetCore

final class ExistingWidgetTests: XCTestCase {
    private var folder = FileManager.default.temporaryDirectory

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dw-edit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func install(_ id: String, values: [String: String] = [:]) throws -> URL {
        let template = try XCTUnwrap(WidgetTemplate.all.first { $0.id == id })
        return try template.install(try template.definition(), values: values, in: folder)
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: Which files can be written over

    func testAFileTheEditorWroteCanBeWrittenOver() throws {
        XCTAssertTrue(WidgetInstaller.isAsTheEditorWroteIt(try install("battery")))
    }

    func testATouchedOrHandWrittenFileCannot() throws {
        let file = try install("battery")
        try (try read("battery/widget.yaml") + "# my note\n").write(to: file, atomically: true, encoding: .utf8)
        XCTAssertFalse(WidgetInstaller.isAsTheEditorWroteIt(file))
        try "name: a\nlayout: { type: text, value: x }\n".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertFalse(WidgetInstaller.isAsTheEditorWroteIt(file))
    }

    // MARK: Saving changes

    func testSavingKeepsTheScriptsThatAreThere() throws {
        let file = try install("battery")
        let mine = "#!/bin/sh\n# mine\n"
        try mine.write(to: folder.appendingPathComponent("battery/scripts/battery.sh"), atomically: true, encoding: .utf8)
        var definition = try WidgetParser.parse(file: file)
        definition.offset = Offset(x: -1, y: 2)
        try WidgetInstaller.save(definition, to: file, overwriting: true)
        XCTAssertEqual(try WidgetParser.parse(file: file), definition)
        XCTAssertEqual(try read("battery/scripts/battery.sh"), mine)
        XCTAssertTrue(WidgetInstaller.isAsTheEditorWroteIt(file))
    }

    func testNewOptionsMakeANewScript() throws {
        let file = try install("weather")
        let weather = try XCTUnwrap(DataCatalog.source("weather"))
        let definition = try WidgetParser.parse(file: file)
        try WidgetInstaller.save(definition, to: file, overwriting: true, newData: weather, values: ["LOCATION": "Milan"])
        XCTAssertEqual(try WidgetParser.parse(file: file).source?.script, "./scripts/weather-2.sh")
        XCTAssertTrue(try read("weather/scripts/weather-2.sh").contains("LOCATION='Milan'"))
        XCTAssertTrue(try read("weather/scripts/weather.sh").contains("LOCATION=\"Rome\""))
    }

    func testAButtonAddedWhileEditingGetsItsScript() throws {
        let file = try install("battery")
        var definition = try WidgetParser.parse(file: file)
        let next = try XCTUnwrap(DataCatalog.source("now-playing")?.actions.first)
        definition.layout.insert(LayoutNode(.button(ButtonSpec(label: "Next", action: next.buttonAction))), at: [])
        try WidgetInstaller.save(definition, to: file, overwriting: true)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: folder.appendingPathComponent("battery/scripts/music-control.sh").path))
    }

    func testSavingACopyLeavesTheOriginalAlone() throws {
        let original = try install("battery")
        let before = try read("battery/widget.yaml")
        var definition = try WidgetParser.parse(file: original)
        definition.name = "battery2"
        let copy = try WidgetInstaller.prepareCopy(of: original, named: "battery2")
        XCTAssertEqual(WidgetLayout.label(copy), "battery2/widget.yaml")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("battery2/scripts/battery.sh").path))
        try WidgetInstaller.save(definition, to: copy, overwriting: false)
        XCTAssertEqual(try read("battery/widget.yaml"), before)
        XCTAssertThrowsError(try WidgetInstaller.save(definition, to: copy, overwriting: false))
    }

    func testCatalogScriptsAreRecognizedWithTheirOptions() throws {
        _ = try install("weather", values: ["LOCATION": "L'Aquila"])
        let match = try XCTUnwrap(DataCatalog.match(script: folder.appendingPathComponent("weather/scripts/weather.sh")))
        XCTAssertEqual(match.source.id, "weather")
        XCTAssertEqual(match.values, ["LOCATION": "L'Aquila"])
        for source in DataCatalog.all {
            let installed = try source.install(in: folder.appendingPathComponent(source.id))
            let script = folder.appendingPathComponent(source.id).appendingPathComponent(installed.source.script)
            XCTAssertEqual(DataCatalog.match(script: script)?.source.id, source.id)
        }
    }

    func testAnEditedScriptIsNotRecognized() throws {
        _ = try install("battery")
        let script = folder.appendingPathComponent("battery/scripts/battery.sh")
        try (try read("battery/scripts/battery.sh") + "echo more\n").write(to: script, atomically: true, encoding: .utf8)
        XCTAssertNil(DataCatalog.match(script: script))
    }

    // MARK: Opening an existing widget changes nothing by itself

    func testCustomizationKeepsAnyOffset() throws {
        let layout = LayoutNode(.text(TextSpec(value: "a")),
                                style: Style(background: BackgroundSpec(material: .hudWindow, radius: 12.5)))
        for anchor in WidgetAnchor.allCases {
            let definition = WidgetDefinition(name: "a", position: anchor, offset: Offset(x: 37, y: -11), layout: layout)
            XCTAssertEqual(WidgetCustomization(for: definition).apply(to: definition), definition, anchor.rawValue)
        }
    }

    // MARK: Moving

    func testOffsetIsTheReverseOfPlacement() {
        let screen = CGRect(x: 100, y: 50, width: 1000, height: 800)
        for anchor in WidgetAnchor.allCases {
            let offset = CGPoint(x: -37, y: 21)
            let frame = Placement.frame(anchor: anchor, offset: offset, size: CGSize(width: 100, height: 50), in: screen)
            XCTAssertEqual(Placement.offset(of: frame, anchor: anchor, in: screen), offset, anchor.rawValue)
        }
    }

    func testAnchorIsTheNearestPartOfTheScreen() {
        let screen = CGRect(x: 100, y: 50, width: 1000, height: 800)
        func anchor(_ x: CGFloat, _ y: CGFloat) -> WidgetAnchor {
            Placement.nearestAnchor(of: CGRect(x: x, y: y, width: 100, height: 50), in: screen)
        }
        XCTAssertEqual(anchor(110, 780), .topLeft)
        XCTAssertEqual(anchor(980, 780), .topRight)
        XCTAssertEqual(anchor(110, 60), .bottomLeft)
        XCTAssertEqual(anchor(980, 60), .bottomRight)
        XCTAssertEqual(anchor(550, 425), .center)   // 600 - 50, 450 - 25
        XCTAssertEqual(anchor(550, 780), .topCenter)
        XCTAssertEqual(anchor(110, 425), .leftCenter)
        // Just past the middle changes side.
        XCTAssertEqual(anchor(552, 780), .topRight)
        XCTAssertEqual(anchor(547, 780), .topLeft)
    }

    func testRewritingThePositionToo() throws {
        let yaml = """
        name: a
        position: top-right  # corner
        offset: { x: -24, y: 24 }
        layout: { type: text, value: x }
        """
        let moved = try OffsetRewriter.rewrite(yaml, position: .topLeft, offset: Offset(x: 30, y: 12))
        XCTAssertEqual(moved, """
        name: a
        position: top-left  # corner
        offset: {x: 30, y: 12}
        layout: { type: text, value: x }
        """)
        // No `position` line means top-left: one is added only for another anchor.
        let bare = "name: a\nlayout: { type: text, value: x }"
        XCTAssertEqual(try OffsetRewriter.rewrite(bare, position: .topLeft, offset: Offset(x: 4, y: 4)),
                       "name: a\noffset: {x: 4, y: 4}\nlayout: { type: text, value: x }")
        let right = try OffsetRewriter.rewrite(bare, position: .bottomRight, offset: Offset(x: -4, y: -4))
        XCTAssertEqual(try WidgetParser.parse(yaml: right).position, .bottomRight)
        XCTAssertEqual(right, "name: a\nposition: bottom-right\noffset: {x: -4, y: -4}\nlayout: { type: text, value: x }")
    }

    private func rewritten(_ yaml: String, x: Double = -5, y: Double = 8) throws -> String {
        try OffsetRewriter.rewrite(yaml, offset: Offset(x: x, y: y))
    }

    func testRewritingTheOffsetKeepsEverythingElse() throws {
        let yaml = """
        # My widget
        name: a
        position: top-right
        offset: { x: -24, y: 24 }  # away from the corner

        layout: { type: text, value: x } # done
        """
        XCTAssertEqual(try rewritten(yaml), """
        # My widget
        name: a
        position: top-right
        offset: {x: -5, y: 8}  # away from the corner

        layout: { type: text, value: x } # done
        """)
    }

    func testRewritingAnOffsetOnSeveralLines() throws {
        let yaml = "name: a\noffset:\n  x: 1\n  y: 2\nlayout: { type: text, value: x }\n"
        XCTAssertEqual(try rewritten(yaml), "name: a\noffset: {x: -5, y: 8}\nlayout: { type: text, value: x }\n")
    }

    func testRewritingAddsOrRemovesTheLine() throws {
        let without = "name: a\nposition: center\nlayout: { type: text, value: x }\n"
        let with = "name: a\nposition: center\noffset: {x: -5, y: 8}\nlayout: { type: text, value: x }\n"
        XCTAssertEqual(try rewritten(without), with)
        XCTAssertEqual(try rewritten(with, x: 0, y: 0), without)
    }

    func testAMovedEditorFileCanStillBeWrittenOver() throws {
        let file = try install("battery")
        try rewritten(try read("battery/widget.yaml")).write(to: file, atomically: true, encoding: .utf8)
        XCTAssertTrue(WidgetInstaller.isAsTheEditorWroteIt(file))
    }

    func testAFileThatCannotBeRewrittenIsReported() {
        XCTAssertThrowsError(try rewritten("{name: a, offset: {x: 1}, layout: {type: text, value: x}}"))
    }
}
