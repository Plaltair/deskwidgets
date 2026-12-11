import XCTest
@testable import WidgetCore

final class FolderTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("folder-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    private func make(_ name: String, bytes: Int = 1, age: TimeInterval = 0, folder: Bool = false) throws -> URL {
        let url = root.appendingPathComponent(name)
        if folder {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } else {
            try Data(count: bytes).write(to: url)
        }
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: url.path)
        return url
    }

    private func names(_ sort: FolderSort, limit: Int = 50, hidden: Bool = false) throws -> [String] {
        try FolderListing.read(FolderSpec(path: root.path, sort: sort, limit: limit, showHidden: hidden)).entries.map(\.name)
    }

    func testEverySortOrder() throws {
        try make("b.txt", bytes: 10, age: 300)
        try make("a.png", bytes: 300, age: 100)
        try make("c.txt", bytes: 20, age: 200)
        try make("Zdir", age: 400, folder: true)
        XCTAssertEqual(try names(.modified), ["a.png", "c.txt", "b.txt", "Zdir"])
        XCTAssertEqual(try names(.name), ["Zdir", "a.png", "b.txt", "c.txt"])
        XCTAssertEqual(try names(.size).first, "a.png")
        XCTAssertEqual(try names(.kind), ["Zdir", "a.png", "b.txt", "c.txt"])
    }

    func testTheLimitAndWhatDidNotFit() throws {
        for i in 1...5 { try make("f\(i).txt", age: Double(i)) }
        let contents = try FolderListing.read(FolderSpec(path: root.path, limit: 3))
        XCTAssertEqual(contents.entries.count, 3)
        XCTAssertEqual(contents.more, 2)
    }

    func testHiddenFilesOnlyWhenAsked() throws {
        try make(".secret"); try make("seen.txt")
        XCTAssertEqual(try names(.name), ["seen.txt"])
        XCTAssertEqual(Set(try names(.name, hidden: true)), [".secret", "seen.txt"])
    }

    func testAnAppIsOneItemNotAFolder() throws {
        try make("Thing.app", folder: true)
        XCTAssertEqual(try FolderListing.read(FolderSpec(path: root.path)).entries.first?.isFolder, false)
    }

    func testAMissingFolderThrows() {
        XCTAssertThrowsError(try FolderListing.read(FolderSpec(path: root.appendingPathComponent("nope").path)))
    }

    func testTheHomeFolderIsExpanded() {
        XCTAssertEqual(FolderSpec(path: "~/Downloads").url.path, NSHomeDirectory() + "/Downloads")
    }

    // MARK: Dropping

    func testACopyNeverOverwritesAndLeavesTheOriginal() throws {
        let inbox = root.appendingPathComponent("inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let source = try make("a.txt", bytes: 5)
        try Data(repeating: 1, count: 9).write(to: inbox.appendingPathComponent("a.txt"))
        let first = FolderListing.copy([source], into: inbox)
        let second = FolderListing.copy([source], into: inbox)
        XCTAssertEqual(first.map(\.lastPathComponent), ["a 2.txt"])
        XCTAssertEqual(second.map(\.lastPathComponent), ["a 3.txt"])
        XCTAssertEqual(try Data(contentsOf: inbox.appendingPathComponent("a.txt")).count, 9, "the existing file is untouched")
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "the original stays")
    }

    func testNamesWithoutAnExtensionAndFolders() throws {
        let inbox = root.appendingPathComponent("inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let dir = try make("Photos", age: 0, folder: true)
        try make("Photos/x.png")
        XCTAssertEqual(FolderListing.copy([dir], into: inbox).map(\.lastPathComponent), ["Photos"])
        XCTAssertEqual(FolderListing.copy([dir], into: inbox).map(\.lastPathComponent), ["Photos 2"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: inbox.appendingPathComponent("Photos/x.png").path))
    }

    func testAFolderIsNotCopiedIntoItselfOrBackWhereItIs() throws {
        let dir = try make("Loop", age: 0, folder: true)
        let inside = try make("Loop/Inner", age: 0, folder: true)
        XCTAssertTrue(FolderListing.copy([dir], into: dir).isEmpty)
        XCTAssertTrue(FolderListing.copy([dir], into: inside).isEmpty)
        let file = try make("Loop/f.txt")
        XCTAssertTrue(FolderListing.copy([file], into: dir).isEmpty, "already there")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted(), ["Inner", "f.txt"])
    }

    func testDropIsOffUnlessAsked() throws {
        let off = try XCTUnwrap(try parse("{ type: folder, path: /tmp }").layout.folders.first)
        XCTAssertEqual(off.drop, .none)
        let on = try XCTUnwrap(try parse("{ type: folder, path: /tmp, drop: copy }").layout.folders.first)
        XCTAssertEqual(on.drop, .copy)
        XCTAssertThrowsError(try parse("{ type: folder, path: /tmp, drop: move }"))
        let again = try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: try parse("{ type: folder, path: /tmp, drop: copy }")))
        XCTAssertEqual(again.layout.folders.first?.drop, .copy)
    }

    // MARK: Files

    private func parse(_ node: String, extra: String = "") throws -> WidgetDefinition {
        try WidgetParser.parse(yaml: "name: f\n\(extra)layout:\n  type: vstack\n  children:\n    - \(node)\n")
    }

    func testAFolderIsReadWithItsDefaults() throws {
        let spec = try XCTUnwrap(try parse("{ type: folder, path: \"~/Downloads\" }").layout.folders.first)
        XCTAssertEqual(spec, FolderSpec(path: "~/Downloads"))
        let custom = try XCTUnwrap(try parse("{ type: folder, path: /tmp, view: grid, sort: size, limit: 3, show_hidden: true, columns: 5, detail: none }").layout.folders.first)
        XCTAssertEqual(custom, FolderSpec(path: "/tmp", view: .grid, sort: .size, limit: 3, showHidden: true, columns: 5, detail: .none))
    }

    func testAFolderNeedsAFixedPathAndTheMouse() {
        XCTAssertThrowsError(try parse("{ type: folder }"))
        XCTAssertThrowsError(try parse("{ type: folder, path: \"{{ where }}\" }"))
        XCTAssertThrowsError(try parse("{ type: folder, path: /tmp, view: cube }"))
        XCTAssertThrowsError(try parse("{ type: folder, path: /tmp }", extra: "click_through: true\n"))
    }

    func testAFolderSurvivesBeingWritten() throws {
        let widget = try parse("{ type: folder, path: /tmp, view: grid, sort: name, limit: 4, show_hidden: true, columns: 3, detail: size }")
        let again = try WidgetParser.parse(yaml: try WidgetWriter.yaml(for: widget))
        XCTAssertEqual(again.layout.folders, widget.layout.folders)
        let plain = WidgetDefinition(name: "f", layout: LayoutNode(.folder(FolderSpec(path: "/tmp"))))
        let yaml = try WidgetWriter.yaml(for: plain)
        for key in ["view", "sort", "limit", "show_hidden", "columns", "detail"] { XCTAssertFalse(yaml.contains(key), key) }
    }
}
