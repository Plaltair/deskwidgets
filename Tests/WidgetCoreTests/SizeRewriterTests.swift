import XCTest
import WidgetCore

final class SizeRewriterTests: XCTestCase {
    private func size(_ yaml: String) throws -> [Double?] {
        let style = try WidgetParser.parse(yaml: yaml).layout.style
        return [style.width, style.height]
    }

    func testAddsTheSizeAfterTheTypeAndKeepsEverythingElse() throws {
        let yaml = """
        name: a  # mine
        layout:
          # the box
          type: vstack
          children:
            - type: text
              value: hi
              width: 50
        """
        let result = try SizeRewriter.rewrite(yaml, width: 200, height: nil)
        XCTAssertEqual(result, yaml.replacingOccurrences(of: "  type: vstack\n", with: "  type: vstack\n  width: 200\n"))
    }

    func testChangesAndRemovesWhatIsThere() throws {
        let yaml = """
        name: a
        layout:
          type: vstack
          width: 200  # wide
          height: 100
          children:
            - { type: text, value: hi }
        """
        let changed = try SizeRewriter.rewrite(yaml, width: 260, height: 120)
        XCTAssertTrue(changed.contains("  width: 260   # wide") || changed.contains("  width: 260  # wide"))
        XCTAssertEqual(try size(changed), [260, 120])
        let removed = try SizeRewriter.rewrite(yaml, width: nil, height: nil)
        XCTAssertEqual(removed, """
        name: a
        layout:
          type: vstack
          children:
            - { type: text, value: hi }
        """)
    }

    func testWorksWithBracesOnOneLine() throws {
        let yaml = "name: a\nlayout: { type: text, value: \"a, {b}\" }\n"
        let wide = try SizeRewriter.rewrite(yaml, width: 200, height: 80)
        XCTAssertEqual(try size(wide), [200, 80])
        let back = try SizeRewriter.rewrite(wide, width: nil, height: nil)
        XCTAssertEqual(back, yaml)
        let lastRemoved = try SizeRewriter.rewrite("name: a\nlayout: { type: text, value: hi, width: 90 }\n",
                                                   width: nil, height: nil)
        XCTAssertEqual(lastRemoved, "name: a\nlayout: { type: text, value: hi }\n")
    }

    func testWorksWithBracesOnSeveralLinesAndKeysAfterTheLayout() throws {
        let yaml = """
        name: a
        layout: {
          type: text,
          value: hi,
          background: { color: "#000000", radius: 8 }
        }
        position: top-left
        """
        let result = try SizeRewriter.rewrite(yaml, width: 120, height: nil)
        XCTAssertEqual(try size(result), [120, nil])
        XCTAssertTrue(result.hasSuffix("position: top-left"))
    }

    func testEveryExampleCanBeResizedAndPutBack() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Examples/widgets").standardized
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "yaml" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let yaml = try String(contentsOf: file, encoding: .utf8)
            let resized = try SizeRewriter.rewrite(yaml, width: 333, height: 222)
            XCTAssertEqual(try size(resized), [333, 222], file.lastPathComponent)
            XCTAssertEqual(try size(SizeRewriter.rewrite(resized, width: nil, height: nil)), [nil, nil],
                           file.lastPathComponent)
        }
    }

    func testRefusesAnInvalidFile() {
        XCTAssertThrowsError(try SizeRewriter.rewrite("name: a\n", width: 10, height: nil))
    }
}
