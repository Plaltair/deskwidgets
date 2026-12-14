import XCTest
@testable import WidgetCore

final class WidgetPackageTests: XCTestCase {
    private var folder = FileManager.default.temporaryDirectory

    private let examples = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Examples/widgets")

    private let widget = """
    # my comment
    name: hello
    source: { script: ./scripts/hello.sh }
    layout: { type: text, value: "{{ text }}" }
    """

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("dw-package-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("scripts"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func archive(_ extra: [String: String] = [:], widget text: String? = nil,
                         manifest: String = "format: 1") -> Data {
        var files = ["package.yaml": manifest, "widget.yaml": text ?? widget, "scripts/hello.sh": "#!/bin/sh\n"]
        files.merge(extra) { $1 }
        return ZipArchive.write(files.mapValues { Data($0.utf8) })
    }

    private func assertFails(_ data: Data, _ expected: WidgetPackageError, line: UInt = #line) {
        XCTAssertThrowsError(try WidgetPackage(archive: data), line: line) {
            XCTAssertEqual($0 as? WidgetPackageError, expected, line: line)
        }
    }

    private func run(_ tool: String, _ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    func testEveryExampleSurvivesPackaging() throws {
        let names = try FileManager.default.contentsOfDirectory(atPath: examples.path).filter { $0.hasSuffix(".yaml") }
        XCTAssertFalse(names.isEmpty)
        for name in names {
            let package = try WidgetPackage(widgetFile: examples.appendingPathComponent(name))
            XCTAssertEqual(try WidgetPackage(archive: package.archive()), package, name)
        }
    }

    func testAPackageKeepsTheTextThePicturesAndTheManifest() throws {
        let manifest = PackageManifest(description: "Le foto: \"mie\"", author: "1.0", requires: "0.4.0")
        let file = examples.appendingPathComponent("slideshow.yaml")
        let package = try WidgetPackage(archive: try WidgetPackage(widgetFile: file, manifest: manifest).archive())
        XCTAssertEqual(package.manifest, manifest)
        XCTAssertEqual(package.widgetText, try String(contentsOf: file, encoding: .utf8))
        XCTAssertNotNil(package.files["images/slideshow/dunes.jpg"])
        XCTAssertNotNil(package.files["scripts/slideshow-step.sh"])
    }

    func testOtherToolsOpenItAndTheFinderCanMakeOne() throws {
        let zip = folder.appendingPathComponent("a.deskwidget")
        let package = try WidgetPackage(widgetFile: examples.appendingPathComponent("slideshow.yaml"))
        try package.archive().write(to: zip)
        XCTAssertEqual(try run("/usr/bin/unzip", ["-tq", zip.path]), 0)

        // As "Compress" does: compressed, inside a folder, with the Finder's own extras.
        let out = folder.appendingPathComponent("slideshow")
        XCTAssertEqual(try run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path]), 0)
        let again = folder.appendingPathComponent("b.deskwidget")
        XCTAssertEqual(try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", out.path, again.path]), 0)
        XCTAssertEqual(try WidgetPackage(contentsOf: again), package)
    }

    func testPathsThatLeaveTheFolderAreRefused() {
        for path in ["../x", "scripts/../../x", "/etc/x", "scripts/.hidden", "scripts\\x"] {
            assertFails(archive([path: "x"]), .unsafePath(path))
        }
        assertFails(archive(["scripts/HELLO.sh": "x"]), .unsafePath("scripts/hello.sh"))
    }

    func testWhatDoesNotBelongOrIsMissingIsRefused() {
        assertFails(archive(["config.yaml": "x"]), .unexpectedFile("config.yaml"))
        assertFails(archive(widget: widget.replacingOccurrences(of: "hello.sh", with: "other.sh")),
                    .missingFile("./scripts/other.sh"))
        assertFails(archive(widget: widget.replacingOccurrences(of: "./scripts/hello.sh", with: "../hello.sh")),
                    .notInFolder("../hello.sh"))
        assertFails(archive(manifest: "format: 2"), .newerFormat)
        assertFails(archive(manifest: "hello"), .badManifest)
        assertFails(Data("not a zip".utf8), .damaged)
        XCTAssertThrowsError(try WidgetPackage(archive: archive(widget: "name: hello")))
    }

    func testAChangedByteIsNoticed() throws {
        var data = archive(["scripts/note": "abcdef"])
        let range = try XCTUnwrap(data.range(of: Data("abcdef".utf8)))
        data[range.lowerBound] = UInt8(ascii: "z")
        assertFails(data, .damaged)
    }

    func testALinkInTheArchiveIsRefused() throws {
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("scripts/link"),
                                                   withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
        let zip = folder.appendingPathComponent("link.zip")
        XCTAssertEqual(try run("/usr/bin/ditto", ["-c", "-k", folder.path, zip.path]), 0)
        assertFails(try Data(contentsOf: zip), .unsafePath("scripts/link"))
    }

    func testExportingNeverFollowsALinkOutOfTheFolder() throws {
        let file = folder.appendingPathComponent("hello.yaml")
        try widget.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("scripts/hello.sh"),
                                                   withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
        XCTAssertThrowsError(try WidgetPackage(widgetFile: file)) {
            XCTAssertEqual($0 as? WidgetPackageError, .unsafePath("scripts/hello.sh"))
        }
    }
}
