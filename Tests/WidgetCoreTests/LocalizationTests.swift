import Foundation
import XCTest

/// The text the user reads lives in `Localizable.xcstrings`, never in the code: see "Text the user reads" in AGENTS.md.
final class LocalizationTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Source folder and the catalog next to it.
    private static let modules: [(folder: String, catalog: String)] = [
        ("Sources/WidgetCore", "Sources/WidgetCore/Resources/Localizable.xcstrings"),
        ("Sources/WidgetUI", "Sources/WidgetUI/Resources/Localizable.xcstrings"),
        ("deskwidgets", "deskwidgets/Localizable.xcstrings"),
    ]

    private func swiftFiles(in folder: String) -> [URL] {
        let base = Self.root.appendingPathComponent(folder)
        let enumerator = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)
        return (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }.sorted { $0.path < $1.path }
    }

    private func catalog(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.root.appendingPathComponent(path))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(json["strings"] as? [String: Any])
    }

    private func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\t", with: "\t").replacingOccurrences(of: "\\\\", with: "\\")
    }

    func testEveryTextCallIsInItsCatalogAndNothingElse() throws {
        let call = try NSRegularExpression(pattern: #"(?<![A-Za-z0-9_.])L\("((?:[^"\\]|\\.)*)""#)
        for (folder, path) in Self.modules {
            var used = Set<String>()
            for file in swiftFiles(in: folder) {
                let text = try String(contentsOf: file, encoding: .utf8)
                for match in call.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                    if let range = Range(match.range(at: 1), in: text) { used.insert(unescape(String(text[range]))) }
                }
            }
            let known = Set(try catalog(path).keys)
            XCTAssertEqual(used.subtracting(known).sorted(), [], "\(path) lacks these: run python3 Tools/update-strings.py")
            XCTAssertEqual(known.subtracting(used).sorted(), [], "\(path) has unused keys: run python3 Tools/update-strings.py")
        }
    }

    func testTheEnglishTextIsTheKey() throws {
        for (_, path) in Self.modules {
            for (key, entry) in try catalog(path) {
                let english = ((((entry as? [String: Any])?["localizations"] as? [String: Any])?["en"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                XCTAssertEqual(english, key, "\(path): the English text of '\(key)' must be the key")
            }
        }
    }

    /// A bare literal in a view or a menu is shown as typed, so it would never be translated.
    func testNoUserTextIsWrittenDirectlyInTheViews() throws {
        let patterns = [
            #"\b(Text|Button|Toggle|Picker|TextField|Section|Menu|Label|Stepper|SecureField|TableColumn|ColorPicker|LabeledContent|note|number|fixedSize|distance|SliderRow|switcher|galleryRow)\("((?:[^"\\]|\\.)*)""#,
            #"\.(help|accessibilityLabel|accessibilityHint|accessibilityValue|confirmationDialog)\("((?:[^"\\]|\\.)*)""#,
            #"(NSMenuItem\(title: |addButton\(withTitle: |addItem\(withTitle: |NSMenu\(title: )"((?:[^"\\]|\\.)*)""#,
            #"\.(messageText|informativeText|toolTip|title|message|prompt) = "((?:[^"\\]|\\.)*)""#,
        ].map { try! NSRegularExpression(pattern: $0) }
        var offenders: [String] = []
        for folder in ["Sources/WidgetUI", "deskwidgets"] {
            for file in swiftFiles(in: folder) {
                let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
                for (index, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                    for pattern in patterns {
                        for match in pattern.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                            guard let range = Range(match.range(at: 2), in: line) else { continue }
                            // Names of values (`\($0.name)`) are not words; "×" and "·" are not text.
                            let words = String(line[range]).replacingOccurrences(of: #"\\\(.*?\)"#, with: "", options: .regularExpression)
                            // An interpolated literal is a `LocalizedStringKey`: Xcode's build adds it to the catalog
                            // by itself. Write `Text(verbatim:)` or pass a `String`.
                            if String(line[range]).contains("\\(") || words.range(of: "[A-Za-z]{2}", options: .regularExpression) != nil {
                                offenders.append("\(file.lastPathComponent):\(index + 1): \(line.trimmingCharacters(in: .whitespaces))")
                            }
                        }
                    }
                }
            }
        }
        XCTAssertEqual(offenders, [], "Write the text as L(\"…\") so it can be translated")
    }
}
