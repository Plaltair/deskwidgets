import XCTest
@testable import WidgetCore

final class CustomScriptTests: XCTestCase {
    private var root = FileManager.default.temporaryDirectory
    private var widgets: URL { root.appendingPathComponent("widgets") }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("dw-script-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: widgets, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func file(_ path: String, _ text: String = "#!/bin/sh\necho '{}'\n") throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func widget(using script: CustomScript, name: String = "mine") -> WidgetDefinition {
        WidgetDefinition(name: name, source: SourceSpec(script: script.scriptPath),
                         layout: LayoutNode(.text(TextSpec(value: "x"))))
    }

    func testAScriptFromElsewhereIsCopiedAndMadeExecutable() throws {
        let script = try CustomScript(file: try file("elsewhere/my data.py", "#!/usr/bin/env python3\n"),
                                      widgetFolder: widgets)
        let saved = try WidgetInstaller.install(widget(using: script), script: script, in: widgets)
        XCTAssertEqual(try WidgetParser.parse(file: saved).source?.script, "./scripts/my data.py")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: saved.deletingLastPathComponent().appendingPathComponent("scripts/my data.py").path))
    }

    func testACopyNeverOverwritesAnotherScript() throws {
        _ = try file("widgets/mine/scripts/data.py", "#!/bin/sh\n# other\n")
        let script = try CustomScript(file: try file("elsewhere/data.py"), widgetFolder: widgets)
        let saved = try WidgetInstaller.install(widget(using: script), script: script, in: widgets)
        XCTAssertEqual(try WidgetParser.parse(file: saved).source?.script, "./scripts/data-2.py")
    }

    func testAScriptNamedLikeABundledOneIsTheUsersOwn() throws {
        let mine = "#!/bin/sh\n# not the bundled clock\n"
        let script = try CustomScript(file: try file("elsewhere/clock.sh", mine), widgetFolder: widgets)
        try WidgetInstaller.install(widget(using: script), script: script, in: widgets)
        XCTAssertEqual(try String(contentsOf: widgets.appendingPathComponent("mine/scripts/clock.sh"), encoding: .utf8), mine)
    }

    func testAScriptAlreadyInTheWidgetsFolderIsUsedWhereItIs() throws {
        let url = try file("widgets/mine/tools/data.sh")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        let script = try CustomScript(file: url, widgetFolder: widgets.appendingPathComponent("mine"))
        XCTAssertEqual(script.scriptPath, "./tools/data.sh")
        let saved = try WidgetInstaller.install(widget(using: script), script: script, in: widgets)
        XCTAssertEqual(try WidgetParser.parse(file: saved).source?.script, "./tools/data.sh")
        XCTAssertFalse(FileManager.default.fileExists(atPath: widgets.appendingPathComponent("mine/scripts").path))
    }

    func testAScriptFollowsAWidgetThatEndsUpElsewhere() throws {
        let url = try file("widgets/old/tools/data.sh")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        let script = try CustomScript(file: url, widgetFolder: widgets.appendingPathComponent("old"))
        let saved = try WidgetInstaller.install(widget(using: script), script: script, in: widgets)
        XCTAssertEqual(try WidgetParser.parse(file: saved).source?.script, "./scripts/data.sh")
    }

    func testEditingAWidgetCanChangeItsScript() throws {
        let first = try CustomScript(file: try file("elsewhere/one.sh"), widgetFolder: widgets)
        let saved = try WidgetInstaller.install(widget(using: first), script: first, in: widgets)
        let second = try CustomScript(file: try file("elsewhere/two.sh"), widgetFolder: widgets)
        try WidgetInstaller.save(widget(using: second), to: saved, overwriting: true, script: second)
        XCTAssertEqual(try WidgetParser.parse(file: saved).source?.script, "./scripts/two.sh")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: saved.deletingLastPathComponent().appendingPathComponent("scripts/two.sh").path))
    }

    func testFilesThatAreNotScriptsAreRefused() throws {
        XCTAssertThrowsError(try CustomScript(file: try file("a.txt", "hello"), widgetFolder: widgets))
        XCTAssertThrowsError(try CustomScript(file: root.appendingPathComponent("missing"), widgetFolder: widgets))
        // In the folder but not executable: it would never run.
        XCTAssertThrowsError(try CustomScript(file: try file("widgets/plain.sh"), widgetFolder: widgets))
    }

    func testTheOutputBecomesNamedValues() throws {
        let json = #"{"cpu": {"percent": 12.5}, "name": "Mac", "busy": false, "count": "3", "bad key": 1, "files": [{"title": "a"}], "tags": ["x"]}"#
        let source = DataSource.describing(try OutputParser.parse(Data(json.utf8), format: .json), scriptName: "a.sh")
        XCTAssertEqual(source.fields.map(\.path), ["busy", "count", "cpu.percent", "files", "name", "tags"])
        XCTAssertEqual(source.numberFields.map(\.path), ["cpu.percent", "count"])
        XCTAssertEqual(source.listFields.map(\.path), ["files", "tags"])
        XCTAssertEqual(source.field("name")?.text, "{{ name }}")
    }

    func testEveryElementWorksWithTheValuesOfAScript() throws {
        let json = #"{"percent": 10, "title": "a", "rows": [{"label": "x"}], "words": ["y"]}"#
        let source = DataSource.describing(try OutputParser.parse(Data(json.utf8), format: .json), scriptName: "a.sh")
        for type in ElementType.allCases where type.isAvailable(with: source) {
            let widget = WidgetDefinition(name: "a", layout: type.make(with: source))
            XCTAssertNoThrow(try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: widget)), type.rawValue)
        }
    }
}
