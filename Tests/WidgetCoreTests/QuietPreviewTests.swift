import XCTest
import WidgetCore

final class QuietPreviewTests: XCTestCase {
    private let examples = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Examples/widgets")

    private func canPreview(_ example: String) throws -> Bool {
        let file = examples.appendingPathComponent("\(example).yaml")
        return DataCatalog.canPreviewWithoutAsking(try WidgetParser.parse(file: file), widgetFile: file)
    }

    func testBundledScriptsThatStayOnTheMacRun() throws {
        XCTAssertTrue(try canPreview("clock"))
        XCTAssertTrue(try canPreview("battery"))
    }

    func testScriptsThatUseTheInternetOrNeedAPermissionDoNot() throws {
        XCTAssertFalse(try canPreview("weather"))
        XCTAssertFalse(try canPreview("photo-of-the-day"))
        XCTAssertFalse(try canPreview("now-playing"))
        XCTAssertFalse(try canPreview("next-event"))
    }

    func testAChangedScriptDoesNotRunEvenWithTheSameName() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("scripts"), withIntermediateDirectories: true)
        try "#!/bin/sh\necho '{}'\n".write(to: folder.appendingPathComponent("scripts/clock.sh"), atomically: true, encoding: .utf8)
        let file = folder.appendingPathComponent("clock.yaml")
        try FileManager.default.copyItem(at: examples.appendingPathComponent("clock.yaml"), to: file)
        XCTAssertFalse(DataCatalog.canPreviewWithoutAsking(try WidgetParser.parse(file: file), widgetFile: file))
    }
}
