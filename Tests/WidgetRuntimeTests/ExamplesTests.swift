@testable import WidgetCore
import XCTest
@testable import WidgetRuntime

/// Keeps the shipped examples honest: they must stay valid, and their scripts must keep producing what the widgets read.
final class ExamplesTests: XCTestCase {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let widgets = root.appendingPathComponent("Examples/widgets")

    private func exampleFiles() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: Self.widgets, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "yaml" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func testThereAreAtLeastSixExamples() throws {
        XCTAssertGreaterThanOrEqual(try exampleFiles().count, 6)
    }

    func testEveryExampleIsValidAndSafe() throws {
        var names = Set<String>()
        for file in try exampleFiles() {
            let definition = try WidgetParser.parse(file: file)
            XCTAssertEqual(definition.name, file.deletingPathExtension().lastPathComponent, "name must match the file name")
            XCTAssertTrue(names.insert(definition.name).inserted, "duplicate name \(definition.name)")
            XCTAssertEqual(SuspiciousPatternScanner.scan(try String(contentsOf: file, encoding: .utf8)).count, 0)

            let source = try XCTUnwrap(definition.source, "\(file.lastPathComponent) has no source")
            XCTAssertGreaterThanOrEqual(source.interval, SourceSpec.minimumInterval)
            let script = try XCTUnwrap(ScriptPath.resolve(source.script, widgetFile: file), "script escapes the folder")
            XCTAssertTrue(FileManager.default.isExecutableFile(atPath: script.path), "\(script.lastPathComponent) is not executable")
            let text = try String(contentsOf: script, encoding: .utf8)
            XCTAssertTrue(text.hasPrefix("#!"), "\(script.lastPathComponent) needs a shebang")
            XCTAssertEqual(SuspiciousPatternScanner.scan(text, file: script.lastPathComponent).count, 0,
                           "\(script.lastPathComponent) trips the suspicious-pattern scanner")
        }
    }

    // MARK: Scripts

    private func run(_ name: String, arguments: [String] = []) async throws -> TemplateValue {
        let script = Self.widgets.appendingPathComponent("scripts/\(name).sh")
        let env = ScriptEnvironment.make(widgetName: name, configDirectory: Self.widgets)
        let result = try await ScriptRunner.run(ScriptRequest(executable: script, arguments: arguments,
                                                              workingDirectory: Self.widgets, environment: env, timeout: 15))
        return try OutputParser.parse(result.stdout, format: .json)
    }

    func testClockScript() async throws {
        let v = try await run("clock")
        let time = try XCTUnwrap(v.lookup([.key("time")]).asNumber)
        XCTAssertLessThan(abs(time - Date().timeIntervalSince1970), 10)
    }

    func testSystemScript() async throws {
        let v = try await run("system")
        for path in [["cpu", "percent"], ["mem", "percent"]] {
            let n = try XCTUnwrap(v.lookup(path.map { .key($0) }).asNumber, "\(path)")
            XCTAssertTrue((0...100).contains(n), "\(path) = \(n)")
        }
        XCTAssertGreaterThan(try XCTUnwrap(v.lookup([.key("mem"), .key("total_gb")]).asNumber), 0)
        XCTAssertGreaterThan(try XCTUnwrap(v.lookup([.key("mem"), .key("used_gb")]).asNumber), 0)
    }

    func testSystemScriptIgnoresTheUsersLocaleDecimalSeparator() async throws {
        let script = Self.widgets.appendingPathComponent("scripts/system.sh")
        var env = ScriptEnvironment.make(widgetName: "system", configDirectory: Self.widgets)
        env["LANG"] = "it_IT.UTF-8"
        env["LC_ALL"] = "it_IT.UTF-8"
        let result = try await ScriptRunner.run(ScriptRequest(executable: script, workingDirectory: Self.widgets, environment: env))
        XCTAssertNoThrow(try OutputParser.parse(result.stdout, format: .json), "a comma decimal would break the JSON")
    }

    func testBatteryScript() async throws {
        let v = try await run("battery")
        guard case .bool(let has) = v.lookup([.key("has_battery")]) else { return XCTFail("has_battery must be a boolean") }
        if has {
            let percent = try XCTUnwrap(v.lookup([.key("percent")]).asNumber)
            XCTAssertTrue((0...100).contains(percent))
            guard case .bool = v.lookup([.key("charging")]) else { return XCTFail("charging must be a boolean") }
        }
    }

    func testNowPlayingScriptAlwaysReportsAState() async throws {
        let v = try await run("now-playing")
        guard case .bool(let playing) = v.lookup([.key("playing")]) else { return XCTFail("playing must be a boolean") }
        guard case .bool(let hasTrack) = v.lookup([.key("has_track")]) else { return XCTFail("has_track must be a boolean") }
        XCTAssertTrue(!playing || hasTrack, "a playing player always has a track")
        if hasTrack { XCTAssertFalse(v.lookup([.key("title")]).displayString.isEmpty) }
    }

    func testNowPlayingWidgetSwitchesItsButtonIconBetweenPlayAndPause() throws {
        let file = Self.widgets.appendingPathComponent("now-playing.yaml")
        let definition = try WidgetParser.parse(file: file)
        let icons = definition.layout.buttons.compactMap(\.icon)
        let toggle = try XCTUnwrap(icons.first { $0.contains("pause.fill") }, "the play/pause button must be dynamic")
        let resolver = TemplateResolver()
        XCTAssertEqual(resolver.resolve(toggle, context: .object(["playing": .bool(true)])), "pause.fill")
        XCTAssertEqual(resolver.resolve(toggle, context: .object(["playing": .bool(false)])), "play.fill")
    }

    func testNextEventScriptDegradesGracefully() async throws {
        let v = try await run("next-event")
        guard case .bool(let has) = v.lookup([.key("has_event")]) else { return XCTFail("has_event must be a boolean") }
        if has { XCTAssertFalse(v.lookup([.key("title")]).displayString.isEmpty) }
    }

    private func cells(_ v: TemplateValue, week: Int) -> [String] {
        guard case .array(let items) = v.lookup([.key("w\(week)")]) else { return [] }
        return items.map { $0.displayString }
    }

    func testCalendarGridForKnownMonths() async throws {
        // month: (weekday of the 1st, 1 = Monday; number of days)
        let months = ["2026-12": (2, 31), "2027-02": (1, 28), "2027-08": (7, 31), "2024-02": (4, 29)]
        let now = Calendar.current.dateComponents([.year, .month], from: Date())
        let current = String(format: "%04d-%02d", now.year ?? 0, now.month ?? 0)
        for (month, expected) in months {
            let v = try await run("calendar", arguments: [month])
            let grid = (0..<6).flatMap { cells(v, week: $0) }
            XCTAssertEqual(grid.count, 42, month)
            let days = grid.filter { !$0.isEmpty }
            XCTAssertEqual(days, (1...expected.1).map(String.init), "\(month): days must be 1...N in order")
            XCTAssertEqual(grid.firstIndex(of: "1"), expected.0 - 1, "\(month): wrong column for the 1st")
            if month != current {
                XCTAssertEqual(v.lookup([.key("today")]).displayString, "", "\(month) is not the current month")
            }
        }
    }

    func testCalendarMarksTodayInTheCurrentMonth() async throws {
        let v = try await run("calendar")
        let day = Calendar.current.component(.day, from: Date())
        XCTAssertEqual(v.lookup([.key("today")]).displayString, String(day))
        XCTAssertFalse(v.lookup([.key("title")]).displayString.isEmpty)
        XCTAssertTrue((0..<7).allSatisfy { !v.lookup([.key("d\($0)")]).displayString.isEmpty })
    }

    func testCalendarRejectsABadMonthWithoutNoise() async throws {
        let v = try await run("calendar", arguments: ["bogus"])
        XCTAssertEqual(v.lookup([.key("error")]), .string("bad month, use YYYY-MM"))
    }

    func testMusicControlRejectsUnknownCommandsWithoutTouchingAPlayer() async throws {
        // Only the invalid-argument path is run: the other commands would really play, pause or skip a track.
        let script = Self.widgets.appendingPathComponent("scripts/music-control.sh")
        let env = ScriptEnvironment.make(widgetName: "music", configDirectory: Self.widgets)
        do {
            _ = try await ScriptRunner.run(ScriptRequest(executable: script, arguments: ["explode"], workingDirectory: Self.widgets, environment: env))
            XCTFail("an unknown command must fail")
        } catch ScriptError.failed(let code, let stderr) {
            XCTAssertEqual(code, 2)
            XCTAssertTrue(stderr.contains("usage:"))
        }
    }

    // MARK: Weather (parsing only: no network in tests)

    private func weather(stdin: String) throws -> TemplateValue {
        let process = Process()
        process.executableURL = Self.widgets.appendingPathComponent("scripts/weather.sh")
        process.arguments = ["--stdin"]
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        input.fileHandleForWriting.write(Data(stdin.utf8))
        try input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return try OutputParser.parse(data, format: .json)
    }

    private func wttr(code: String, desc: String = "Sunny") -> String {
        #"{"current_condition":[{"temp_C":"21","FeelsLikeC":"19","humidity":"55","windspeedKmph":"12","weatherCode":"\#(code)","weatherDesc":[{"value":"\#(desc)"}]}]}"#
    }

    func testWeatherParsing() throws {
        let v = try weather(stdin: wttr(code: "116", desc: "Partly cloudy"))
        XCTAssertEqual(v.lookup([.key("temp")]), .number(21))
        XCTAssertEqual(v.lookup([.key("feels_like")]), .number(19))
        XCTAssertEqual(v.lookup([.key("description")]), .string("Partly cloudy"))
        XCTAssertEqual(v.lookup([.key("icon")]), .string("cloud.sun.fill"))
    }

    func testWeatherIconMapping() throws {
        let expected = ["113": "sun.max.fill", "296": "cloud.rain.fill", "338": "snowflake",
                        "389": "cloud.bolt.rain.fill", "248": "cloud.fog.fill", "999": "cloud.fill"]
        for (code, icon) in expected {
            XCTAssertEqual(try weather(stdin: wttr(code: code)).lookup([.key("icon")]), .string(icon), "code \(code)")
        }
    }

    func testWeatherEscapesQuotesAndSurvivesGarbage() throws {
        let v = try weather(stdin: wttr(code: "113", desc: #"Sunny \"bright\""#))
        XCTAssertEqual(v.lookup([.key("temp")]), .number(21), "output must still be valid JSON")
        let bad = try weather(stdin: "not json at all")
        XCTAssertEqual(bad.lookup([.key("error")]), .string("no weather data"))
    }

    // MARK: Installer

    func testInstallerCopiesScriptsAndNeverOverwrites() throws {
        let config = FileManager.default.temporaryDirectory.appendingPathComponent("dw-inst-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: config) }
        func install(_ names: [String]) throws -> String {
            let process = Process()
            process.executableURL = Self.root.appendingPathComponent("Examples/install.sh")
            process.arguments = names
            process.environment = ["XDG_CONFIG_HOME": config.path, "PATH": "/usr/bin:/bin"]
            let out = Pipe()
            process.standardOutput = out
            try process.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            return String(decoding: data, as: UTF8.self)
        }
        let widgets = config.appendingPathComponent("deskwidgets/widgets")
        let first = try install(["system-gauges", "bogus"])
        XCTAssertTrue(first.contains("added  system-gauges"))
        XCTAssertTrue(first.contains("skip   bogus"))
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: widgets.appendingPathComponent("scripts/system.sh").path))

        try "# mine\n".write(to: widgets.appendingPathComponent("system-gauges.yaml"), atomically: true, encoding: .utf8)
        let second = try install(["system-gauges"])
        XCTAssertTrue(second.contains("already installed"))
        XCTAssertEqual(try String(contentsOf: widgets.appendingPathComponent("system-gauges.yaml"), encoding: .utf8), "# mine\n")

        _ = try install([])  // everything
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: widgets.path).filter { $0.hasSuffix(".yaml") }.count,
                       try exampleFiles().count)
    }
}
