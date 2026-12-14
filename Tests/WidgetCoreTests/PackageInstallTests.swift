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

    func testEachWidgetGetsItsOwnFolderAndTheTextIsUntouched() throws {
        let plan = try package().installPlan(in: folder, taken: [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "planning writes nothing")
        try WidgetPackage.install(plan, in: folder)
        XCTAssertEqual(try read("hello/widget.yaml"), widget)
        XCTAssertEqual(try read("hello/images/sun.png"), "sun")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: folder.appendingPathComponent("hello/scripts/go.sh").path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["hello"])
    }

    func testNothingOfTheUsersIsTouched() throws {
        try write("mine", to: "hello.yaml")
        try write("mine", to: "scripts/go.sh")
        try write("mine", to: "hello-2/notes")

        let plan = try package().installPlan(in: folder, taken: ["hello-3"])
        XCTAssertEqual(plan.name, "hello-4")
        try WidgetPackage.install(plan, in: folder)

        for path in ["hello.yaml", "scripts/go.sh", "hello-2/notes"] { XCTAssertEqual(try read(path), "mine", path) }
        XCTAssertEqual(try read("hello-4/widget.yaml"), widget.replacingOccurrences(of: "\"hello\"", with: "\"hello-4\""))
    }

    func testANameTakenMeanwhileLeavesNothingBehind() throws {
        let plan = try package().installPlan(in: folder, taken: [])
        try write("mine", to: "hello/widget.yaml")
        XCTAssertThrowsError(try WidgetPackage.install(plan, in: folder))
        XCTAssertEqual(try read("hello/widget.yaml"), "mine")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["hello"])
    }

    func testBothWaysOfKeepingAWidgetAreFound() throws {
        for path in ["b.yaml", "a/widget.yaml", "scripts/x.yaml", "c/other.yaml", ".d/widget.yaml"] {
            try write("", to: path)
        }
        XCTAssertEqual(WidgetLayout.files(in: folder).map(WidgetLayout.label), ["a/widget.yaml", "b.yaml"])
        for name in ["a", "b", "c", "images"] { XCTAssertTrue(WidgetLayout.isTaken(name, in: folder), name) }
        XCTAssertFalse(WidgetLayout.isTaken("e", in: folder))
    }

    func testASingleFileThatWatchesAroundItIsPackagedForItsOwnFolder() throws {
        let text = "name: n\nsource:\n  script: ./scripts/n.sh\n  on:\n    - file: ../notes.txt  # mine\nlayout: { type: text, value: hi }\n"
        try write(text, to: "n.yaml")
        try write("#!/bin/sh\n", to: "scripts/n.sh")
        let package = try WidgetPackage(widgetFile: folder.appendingPathComponent("n.yaml"))
        XCTAssertEqual(package.widgetText, text.replacingOccurrences(of: "../notes.txt", with: "../../notes.txt"))
    }

    func testAWidgetFolderIsPackagedWithAllItsFiles() throws {
        try write("name: n\nsource: { script: ./scripts/n.sh }\nlayout: { type: text, value: hi }\n", to: "n/widget.yaml")
        try write("#!/bin/sh\n", to: "n/scripts/n.sh")
        try write("data", to: "n/scripts/helper.txt")
        try write("sun", to: "n/images/sun.png")
        try write("kept", to: "n/state")
        let package = try WidgetPackage(widgetFile: folder.appendingPathComponent("n/widget.yaml"))
        XCTAssertEqual(package.files.keys.sorted(), ["images/sun.png", "scripts/helper.txt", "scripts/n.sh"])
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
            XCTAssertEqual(file.lastPathComponent, "widget.yaml")
            XCTAssertEqual(try WidgetPackage(widgetFile: file).files, package.files, name)
        }
    }

    func testNothingCanHideInWhatIsShown() {
        XCTAssertEqual(WidgetPackage.visible("a\u{1b}[2Kb\r\u{202E}c\n\td è 🙂"), "a\\u{1b}[2Kb\\u{d}\\u{202e}c\n\td è 🙂")
    }

    func testWhatMayBePersonalIsPointedOut() throws {
        try write("name: me\nsource: { script: ./scripts/me.sh }\nlayout: { type: text, value: hi }\n", to: "me.yaml")
        try write("#!/bin/sh\nLOCATION='Milan'\n  API_KEY=abc\nNOW=$(date)\nEMPTY=\"\"\nx=1\ncat /Users/me/list\n", to: "scripts/me.sh")
        XCTAssertEqual(try WidgetPackage(widgetFile: folder.appendingPathComponent("me.yaml")).personalLines,
                       ["scripts/me.sh: LOCATION='Milan'", "scripts/me.sh: API_KEY=abc", "scripts/me.sh: cat /Users/me/list"])
    }

    func testTheReviewShowsWhatItRuns() throws {
        let review = try package(widget + "\n    - { type: button, label: Web, action: { open_url: \"https://example.com\" } }\n    - { type: console }\n").review
        XCTAssertEqual(review.scripts.map(\.path), ["scripts/go.sh", "scripts/hello.sh", "scripts/helper.txt"])
        XCTAssertEqual(review.opens, ["https://example.com"])
        XCTAssertTrue(review.hasConsole)
        XCTAssertEqual(review.warnings.map(\.file), ["scripts/go.sh"])
    }
}
