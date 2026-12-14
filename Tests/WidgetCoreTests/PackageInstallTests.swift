import XCTest
@testable import WidgetCore

final class PackageInstallTests: XCTestCase {
    private var folder = FileManager.default.temporaryDirectory

    private let widget = """
    # my comment
    name: "hello"  # the name
    source: { script: ./scripts/hello.sh }
    layout:
      type: vstack
      children:
        - { type: image, path: ./images/sun.png }
        - { type: button, label: Go, action: { run_script: ./scripts/go.sh, args: [hello] } }
    """

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dw-install-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func package(_ text: String? = nil) throws -> WidgetPackage {
        let files = ["package.yaml": "format: 1", "widget.yaml": text ?? widget, "scripts/hello.sh": "#!/bin/sh\necho\n",
                     "scripts/go.sh": "#!/bin/sh\nsudo ls\n", "scripts/helper.txt": "new", "images/sun.png": "sun"]
        return try WidgetPackage(archive: ZipArchive.write(files.mapValues { Data($0.utf8) }))
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
    }

    private func write(_ text: String, to path: String) throws {
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    func testIntoAnEmptyFolderTheTextIsUntouched() throws {
        let plan = try package().installPlan(in: folder, taken: [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "planning writes nothing")
        try WidgetPackage.install(plan, in: folder)
        XCTAssertEqual(try read("hello.yaml"), widget)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: folder.appendingPathComponent("scripts/go.sh").path))
        XCTAssertFalse(FileManager.default.isExecutableFile(atPath: folder.appendingPathComponent("images/sun.png").path))
    }

    func testNothingOfTheUsersIsOverwritten() throws {
        try write("mine", to: "hello.yaml")
        try write("mine", to: "scripts/go.sh")
        try write("mine", to: "scripts/helper.txt")
        try write("mine", to: "images/sun.png")
        try write("#!/bin/sh\necho\n", to: "scripts/hello.sh")

        let plan = try package().installPlan(in: folder, taken: ["hello-2"])
        XCTAssertEqual(plan.name, "hello-3")
        XCTAssertEqual(plan.renamed, ["scripts/go.sh": "scripts/go-2.sh", "images/sun.png": "images/sun-2.png"])
        XCTAssertEqual(plan.kept, ["scripts/helper.txt"])
        XCTAssertNil(plan.files["scripts/hello.sh"], "an identical one is used as it is")
        try WidgetPackage.install(plan, in: folder)

        for path in ["hello.yaml", "scripts/go.sh", "scripts/helper.txt", "images/sun.png"] {
            XCTAssertEqual(try read(path), "mine", path)
        }
        XCTAssertEqual(try read("hello-3.yaml"), widget
            .replacingOccurrences(of: "\"hello\"", with: "\"hello-3\"")
            .replacingOccurrences(of: "scripts/go.sh", with: "scripts/go-2.sh")
            .replacingOccurrences(of: "images/sun.png", with: "images/sun-2.png"))
    }

    func testAScriptAnotherWidgetIsWaitingForIsNotSupplied() throws {
        let plan = try package().installPlan(in: folder, taken: [], reserved: ["scripts/GO.sh"])
        XCTAssertEqual(plan.renamed, ["scripts/go.sh": "scripts/go-2.sh"])
    }

    func testAFailureLeavesNothingBehind() throws {
        let plan = try package().installPlan(in: folder, taken: [])
        try write("mine", to: "hello.yaml")
        XCTAssertThrowsError(try WidgetPackage.install(plan, in: folder))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("scripts/go.sh").path))
        XCTAssertEqual(try read("hello.yaml"), "mine")
    }

    func testEveryExampleExportsAndInstallsIntoAnEmptyFolder() throws {
        let examples = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Examples/widgets")
        for name in try FileManager.default.contentsOfDirectory(atPath: examples.path) where name.hasSuffix(".yaml") {
            let exported = try WidgetPackage(widgetFile: examples.appendingPathComponent(name))
            let target = folder.appendingPathComponent(name)
            let package = try WidgetPackage(archive: exported.archive())
            let file = try WidgetPackage.install(try package.installPlan(in: target, taken: []), in: target)
            XCTAssertEqual(try WidgetParser.parse(file: file), package.definition, name)
            XCTAssertEqual(try WidgetPackage(widgetFile: file).files, package.files, name)
        }
    }

    func testWhatMayBePersonalIsPointedOut() throws {
        try write("name: me\nsource: { script: ./scripts/me.sh }\nlayout: { type: text, value: hi }\n", to: "me.yaml")
        try write("#!/bin/sh\nLOCATION='Milan'\n  API_KEY=abc\nNOW=$(date)\nEMPTY=\"\"\nx=1\ncat /Users/me/list\n", to: "scripts/me.sh")
        XCTAssertEqual(try WidgetPackage(widgetFile: folder.appendingPathComponent("me.yaml")).personalLines,
                       ["scripts/me.sh: LOCATION='Milan'", "scripts/me.sh: API_KEY=abc", "scripts/me.sh: cat /Users/me/list"])
    }

    func testNothingCanHideInWhatIsShown() {
        XCTAssertEqual(WidgetPackage.visible("a\u{1b}[2Kb\r\u{202E}c\n\td è 🙂"), "a\\u{1b}[2Kb\\u{d}\\u{202e}c\n\td è 🙂")
    }

    func testWhatIsInUseInAFolder() throws {
        try write("name: mine\nsource: { script: ./scripts/a.sh }\nlayout: { type: text, value: hi }\n", to: "other.yaml")
        let used = WidgetPackage.inUse(in: folder)
        XCTAssertEqual(used.names, ["mine"])
        XCTAssertEqual(used.scripts, ["scripts/a.sh"])
    }

    func testTheReviewShowsWhatItRuns() throws {
        let review = try package(widget + "\n    - { type: button, label: Web, action: { open_url: \"https://example.com\" } }\n    - { type: console }\n").review
        XCTAssertEqual(review.scripts.map(\.path), ["scripts/go.sh", "scripts/hello.sh", "scripts/helper.txt"])
        XCTAssertEqual(review.opens, ["https://example.com"])
        XCTAssertTrue(review.hasConsole)
        XCTAssertEqual(review.warnings.map(\.file), ["scripts/go.sh"])
    }
}
