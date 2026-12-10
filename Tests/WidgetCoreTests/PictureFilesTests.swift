import XCTest
@testable import WidgetCore

final class PictureFilesTests: XCTestCase {
    private var root = FileManager.default.temporaryDirectory
    private var widgets: URL { root.appendingPathComponent("widgets") }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("dw-picture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: widgets, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func file(_ path: String, _ content: String) throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func widget(_ paths: String...) -> WidgetDefinition {
        let images = paths.map { LayoutNode(.image(ImageSpec(path: $0))) }
        return WidgetDefinition(name: "a", layout: LayoutNode(.vstack(StackSpec(children: images))))
    }

    private func read(_ path: String) throws -> String {
        try String(contentsOf: widgets.appendingPathComponent(path), encoding: .utf8)
    }

    func testAPictureFromElsewhereIsCopiedOnlyWhenSaving() throws {
        var pictures = PictureFiles()
        let path = try pictures.add(try file("elsewhere/my cat.jpg", "cat"), folder: widgets)
        XCTAssertEqual(path, "./images/my cat.jpg")
        XCTAssertFalse(FileManager.default.fileExists(atPath: widgets.appendingPathComponent("images").path))
        XCTAssertEqual(try pictures.copy(for: widget(path), to: widgets), widget(path))
        XCTAssertEqual(try read("images/my cat.jpg"), "cat")
    }

    func testAPictureThatWasTakenAwayIsNotCopied() throws {
        var pictures = PictureFiles()
        _ = try pictures.add(try file("elsewhere/a.png", "a"), folder: widgets)
        _ = try pictures.copy(for: widget(), to: widgets)
        XCTAssertFalse(FileManager.default.fileExists(atPath: widgets.appendingPathComponent("images/a.png").path))
    }

    func testNamesNeverCollide() throws {
        _ = try file("widgets/images/a.png", "already there")
        var pictures = PictureFiles()
        let one = try pictures.add(try file("one/a.png", "one"), folder: widgets)
        let two = try pictures.add(try file("two/a.png", "two"), folder: widgets)
        XCTAssertEqual([one, two], ["./images/a-2.png", "./images/a-3.png"])
        _ = try pictures.copy(for: widget(one, two), to: widgets)
        XCTAssertEqual(try read("images/a.png"), "already there")
        XCTAssertEqual(try read("images/a-2.png"), "one")
        XCTAssertEqual(try read("images/a-3.png"), "two")
    }

    func testAFileThatAppearedMeanwhileIsKept() throws {
        var pictures = PictureFiles()
        let path = try pictures.add(try file("elsewhere/a.png", "mine"), folder: widgets)
        _ = try file("widgets/images/a.png", "new")
        XCTAssertEqual(try pictures.copy(for: widget(path), to: widgets), widget("./images/a-2.png"))
        XCTAssertEqual(try read("images/a.png"), "new")
    }

    func testAPictureAlreadyInTheFolderIsUsedWhereItIs() throws {
        var pictures = PictureFiles()
        XCTAssertEqual(try pictures.add(try file("widgets/mine/a.png", "a"), folder: widgets), "./mine/a.png")
        XCTAssertTrue(pictures.waiting.isEmpty)
    }

    func testAMissingFileIsRefused() {
        var pictures = PictureFiles()
        XCTAssertThrowsError(try pictures.add(root.appendingPathComponent("no.png"), folder: widgets))
    }
}
