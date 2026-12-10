@testable import WidgetCore
import XCTest
@testable import WidgetRuntime

/// The catalog describes the scripts in words; these tests keep the words and the scripts in step.
final class DataCatalogTests: XCTestCase {
    private func allFields(_ fields: [DataField]) -> [DataField] {
        fields.flatMap { field -> [DataField] in
            if case .list(let items) = field.kind { return [field] + allFields(items) }
            return [field]
        }
    }

    func testIdentifiersAreUniqueAndTemplatesAreValid() throws {
        XCTAssertEqual(Set(DataCatalog.all.map(\.id)).count, DataCatalog.all.count)
        for source in DataCatalog.all {
            XCTAssertEqual(Set(source.fields.map(\.id)).count, source.fields.count, source.id)
            XCTAssertGreaterThanOrEqual(source.interval, SourceSpec.minimumInterval, source.id)
            for field in allFields(source.fields) {
                XCTAssertNoThrow(try Template.parse(field.text), "\(source.id).\(field.id)")
                XCTAssertNoThrow(try Template.parse(field.value), "\(source.id).\(field.id)")
            }
        }
    }

    func testEveryFieldIsNamedInItsScript() throws {
        for source in DataCatalog.all {
            let text = try source.scriptText(source.script)
            for field in allFields(source.fields) {
                for key in field.path.split(separator: ".") where key != "item" {
                    XCTAssertTrue(text.contains("\"\(key)\"") || text.contains("\\\"\(key)\\\""),
                                  "\(source.script) does not print '\(key)'")
                }
            }
        }
    }

    func testEveryScriptIsBundledAndSameAsTheExample() throws {
        for source in DataCatalog.all {
            for name in [source.script] + source.controlScripts {
                let example = ExamplesTests.widgets.appendingPathComponent("scripts/\(name)")
                XCTAssertEqual(try source.scriptText(name), try String(contentsOf: example, encoding: .utf8), name)
            }
        }
    }

    func testDefaultOptionsAreValidAndLeaveTheScriptUnchanged() throws {
        for source in DataCatalog.all {
            let original = try source.scriptText(source.script)
            for option in source.options {
                XCTAssertNil(option.problem(with: option.defaultValue))
                XCTAssertEqual(try source.scriptText(source.script, values: [option.id: option.defaultValue]), original)
                XCTAssertTrue(original.contains("\n\(option.id)="), "\(source.script) has no \(option.id)= line")
            }
        }
    }

    func testPlaceOptionIsWrittenAsALiteral() throws {
        let weather = try XCTUnwrap(DataCatalog.source("weather"))
        let text = try weather.scriptText("weather.sh", values: ["LOCATION": "L'Aquila"])
        XCTAssertTrue(text.contains("\nLOCATION='L'\\''Aquila'\n"), text)
    }

    func testOptionsRefuseWhatCouldBreakTheScript() throws {
        let weather = try XCTUnwrap(DataCatalog.source("weather"))
        for bad in ["", "   ", "Rome\"", "Rome; rm -rf ~", "$(whoami)", "a\nb", "Rome?x=1", "a/b", "back\\slash"] {
            XCTAssertThrowsError(try weather.scriptText("weather.sh", values: ["LOCATION": bad]), bad.debugDescription)
        }
        let apps = try XCTUnwrap(DataCatalog.source("top-processes"))
        for bad in ["0", "11", "five", "2.5", "1; ls"] {
            XCTAssertThrowsError(try apps.scriptText("top-processes.sh", values: ["COUNT": bad]), bad)
        }
    }

    // MARK: Installing

    func testInstallCopiesExecutableScripts() throws {
        let folder = try TempFolder()
        let music = try XCTUnwrap(DataCatalog.source("now-playing"))
        let installed = try music.install(in: folder.url)
        XCTAssertEqual(installed.source.script, "./scripts/now-playing.sh")
        XCTAssertEqual(installed.controlScripts, ["music-control.sh": "./scripts/music-control.sh"])
        for name in ["now-playing.sh", "music-control.sh"] {
            XCTAssertTrue(FileManager.default.isExecutableFile(atPath: folder.url.appendingPathComponent("scripts/\(name)").path))
        }
    }

    func testInstallNeverOverwrites() throws {
        let folder = try TempFolder()
        let weather = try XCTUnwrap(DataCatalog.source("weather"))
        let rome = try weather.install(in: folder.url)
        let milan = try weather.install(in: folder.url, values: ["LOCATION": "Milan"])
        let paris = try weather.install(in: folder.url, values: ["LOCATION": "Paris"])
        XCTAssertEqual(rome.source.script, "./scripts/weather.sh")
        XCTAssertEqual(milan.source.script, "./scripts/weather-2.sh")
        XCTAssertEqual(paris.source.script, "./scripts/weather-3.sh")
        XCTAssertTrue(folder.read("scripts/weather.sh").contains("LOCATION=\"Rome\""))
        // Asking again for something already there reuses it.
        XCTAssertEqual(try weather.install(in: folder.url, values: ["LOCATION": "Milan"]), milan)
    }

    func testABadOptionWritesNothing() throws {
        let folder = try TempFolder()
        let weather = try XCTUnwrap(DataCatalog.source("weather"))
        XCTAssertThrowsError(try weather.install(in: folder.url, values: ["LOCATION": "$(id)"]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("scripts").path))
    }

    // MARK: Running

    /// Runs the installed script of `id` in a throwaway folder and returns what it prints.
    private func output(of id: String, values: [String: String] = [:]) async throws -> TemplateValue {
        let folder = try TempFolder()
        let source = try XCTUnwrap(DataCatalog.source(id))
        let installed = try source.install(in: folder.url, values: values)
        var environment = ScriptEnvironment.make(widgetName: id, configDirectory: folder.url)
        environment["TMPDIR"] = folder.url.path
        environment["POMODORO_QUIET"] = "1"
        let script = folder.url.appendingPathComponent(installed.source.script)
        let result = try await ScriptRunner.run(ScriptRequest(executable: script, workingDirectory: folder.url,
                                                              environment: environment, timeout: 15))
        return try OutputParser.parse(result.stdout, format: .json)
    }

    private func value(_ path: String, in data: TemplateValue) -> TemplateValue {
        data.lookup(path.split(separator: ".").map { .key(String($0)) })
    }

    func testLocalSourcesPrintEveryField() async throws {
        for id in ["clock", "system", "pomodoro", "notes"] {
            let data = try await output(of: id)
            for field in try XCTUnwrap(DataCatalog.source(id)).fields {
                XCTAssertNotEqual(value(field.path, in: data), .null, "\(id): \(field.path)")
            }
        }
    }

    func testTheNumberOfAppsFollowsTheOption() async throws {
        let data = try await output(of: "top-processes", values: ["COUNT": "2"])
        XCTAssertEqual(value("processes", in: data).listEntries(limit: 10).count, 2)
    }
}
