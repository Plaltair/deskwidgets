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

            // A widget that only shows a folder, opens a search or follows the clock has no data script.
            guard let source = definition.source else {
                XCTAssertTrue(definition.layout.isInteractive || definition.layout.followsTheClock, "\(file.lastPathComponent) has no source and nothing to do")
                continue
            }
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
        let hour = try XCTUnwrap(v.lookup([.key("hour")]).asNumber)
        XCTAssertEqual(hour, Double(Calendar.current.component(.hour, from: Date())), accuracy: 1)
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

    // MARK: Slideshow

    private var photoCount: Int {
        let dir = Self.widgets.appendingPathComponent("images/slideshow")
        return ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".jpg") }.count
    }

    /// Runs a slideshow script with its own state folder and a UTF-8 locale (where `sh` once mangled the dots).
    private func slideshow(_ script: String, arguments: [String] = [], state: URL) async throws -> TemplateValue? {
        var env = ScriptEnvironment.make(widgetName: "slideshow", configDirectory: Self.widgets)
        env["TMPDIR"] = state.path
        env["LANG"] = "en_US.UTF-8"
        let result = try await ScriptRunner.run(ScriptRequest(
            executable: Self.widgets.appendingPathComponent("scripts/\(script).sh"), arguments: arguments,
            workingDirectory: Self.widgets, environment: env))
        return result.stdout.isEmpty ? nil : try OutputParser.parse(result.stdout, format: .json)
    }

    private func tempState() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dw-slide-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testSlideshowPicksAnExistingPhotoInsideTheWidgetFolder() async throws {
        let output = try await slideshow("slideshow", state: try tempState())
        let v = try XCTUnwrap(output)
        let count = photoCount
        XCTAssertGreaterThanOrEqual(count, 5)
        XCTAssertEqual(v.lookup([.key("count")]).asNumber, Double(count))
        let image = v.lookup([.key("image")]).displayString
        let file = Self.widgets.appendingPathComponent("x.yaml")
        let resolved = try XCTUnwrap(ScriptPath.resolve(image, widgetFile: file), "the photo must stay inside the widget's folder")
        XCTAssertTrue(FileManager.default.fileExists(atPath: resolved.path), image)
        XCTAssertFalse(v.lookup([.key("title")]).displayString.isEmpty)
        let index = try XCTUnwrap(v.lookup([.key("index")]).asNumber)
        XCTAssertTrue((1...Double(count)).contains(index))
    }

    func testSlideshowDotsSurviveAUTF8Locale() async throws {
        let output = try await slideshow("slideshow", state: try tempState())
        let v = try XCTUnwrap(output)
        let dots = v.lookup([.key("dots")]).displayString
        let glyphs = dots.split(separator: " ")
        XCTAssertEqual(glyphs.count, photoCount, dots)
        XCTAssertEqual(glyphs.filter { $0 == "●" }.count, 1, "exactly one dot is filled: \(dots)")
        XCTAssertEqual(glyphs.filter { $0 == "○" }.count, photoCount - 1, dots)
    }

    func testSlideshowStepsForwardAndBackAndWraps() async throws {
        let state = try tempState()
        let count = photoCount
        func index() async throws -> Int {
            let output = try await slideshow("slideshow", state: state)
            return Int(try XCTUnwrap(output?.lookup([.key("index")]).asNumber))
        }
        // Until a first step, the photo follows the clock and can change between two reads. A step restarts
        // the timer, so from here the photo stays for a full period.
        _ = try await slideshow("slideshow-step", arguments: ["next"], state: state)
        let start = try await index()
        _ = try await slideshow("slideshow-step", arguments: ["next"], state: state)
        let afterNext = try await index()
        XCTAssertEqual(afterNext, start % count + 1)
        _ = try await slideshow("slideshow-step", arguments: ["previous"], state: state)
        let back = try await index()
        XCTAssertEqual(back, start)
        for _ in 0..<count { _ = try await slideshow("slideshow-step", arguments: ["next"], state: state) }
        let around = try await index()
        XCTAssertEqual(around, start, "a full turn comes back to the same photo")
        _ = try await slideshow("slideshow-step", arguments: ["previous"], state: state)
        _ = try await slideshow("slideshow-step", arguments: ["previous"], state: state)
        let wrapped = try await index()
        XCTAssertTrue((1...count).contains(wrapped))
    }

    func testSlideshowStepRejectsUnknownCommands() async throws {
        do {
            _ = try await slideshow("slideshow-step", arguments: ["sideways"], state: try tempState())
            XCTFail("must fail")
        } catch ScriptError.failed(let code, _) {
            XCTAssertEqual(code, 2)
        }
    }

    func testSlideshowPhotosAreCreditedAndSmall() throws {
        let dir = Self.widgets.appendingPathComponent("images/slideshow")
        let credits = try String(contentsOf: dir.appendingPathComponent("CREDITS.md"), encoding: .utf8)
        let captions = try String(contentsOf: dir.appendingPathComponent("captions.txt"), encoding: .utf8)
        var total = 0
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path) where name.hasSuffix(".jpg") {
            XCTAssertTrue(credits.contains("`\(name)`"), "\(name) needs a credit")
            XCTAssertTrue(captions.contains("\(name)|"), "\(name) needs a caption")
            total += (try FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent(name).path)[.size] as? Int) ?? 0
        }
        XCTAssertTrue(credits.contains("CC0"))
        XCTAssertLessThan(total, 2_000_000, "the repository should not carry big photos")
    }

    // MARK: Pomodoro

    private func pomodoro(_ script: String, arguments: [String] = [], state: URL) async throws -> TemplateValue? {
        var env = ScriptEnvironment.make(widgetName: "pomodoro", configDirectory: Self.widgets)
        env["TMPDIR"] = state.path
        env["POMODORO_QUIET"] = "1"
        let result = try await ScriptRunner.run(ScriptRequest(
            executable: Self.widgets.appendingPathComponent("scripts/\(script).sh"), arguments: arguments,
            workingDirectory: Self.widgets, environment: env))
        return result.stdout.isEmpty ? nil : try OutputParser.parse(result.stdout, format: .json)
    }

    func testPomodoroStartsPausedAndTogglesSkipsAndResets() async throws {
        let state = try tempState()
        func read() async throws -> TemplateValue {
            let output = try await pomodoro("pomodoro", state: state)
            return try XCTUnwrap(output)
        }
        var v = try await read()
        XCTAssertEqual(v.lookup([.key("phase")]).displayString, "focus")
        XCTAssertEqual(v.lookup([.key("time")]).displayString, "25:00")
        XCTAssertEqual(v.lookup([.key("running")]).displayString, "false")

        _ = try await pomodoro("pomodoro-control", arguments: ["toggle"], state: state)
        v = try await read()
        XCTAssertEqual(v.lookup([.key("running")]).displayString, "true")

        _ = try await pomodoro("pomodoro-control", arguments: ["toggle"], state: state)
        v = try await read()
        XCTAssertEqual(v.lookup([.key("running")]).displayString, "false")

        _ = try await pomodoro("pomodoro-control", arguments: ["skip"], state: state)
        v = try await read()
        XCTAssertEqual(v.lookup([.key("phase")]).displayString, "break")
        XCTAssertEqual(v.lookup([.key("time")]).displayString, "05:00")

        _ = try await pomodoro("pomodoro-control", arguments: ["reset"], state: state)
        v = try await read()
        XCTAssertEqual(v.lookup([.key("phase")]).displayString, "focus")
        XCTAssertEqual(v.lookup([.key("time")]).displayString, "25:00")
    }

    func testPomodoroMovesToTheBreakWhenTimeIsUp() async throws {
        let state = try tempState()
        let past = Int(Date().timeIntervalSince1970) - 5
        try "focus 1 \(past) 3 2\n".write(to: state.appendingPathComponent("deskwidgets-pomodoro"), atomically: true, encoding: .utf8)
        let output = try await pomodoro("pomodoro", state: state)
        let v = try XCTUnwrap(output)
        XCTAssertEqual(v.lookup([.key("phase")]).displayString, "break")
        XCTAssertEqual(v.lookup([.key("running")]).displayString, "false", "it waits for you to press play")
        XCTAssertEqual(v.lookup([.key("sessions")]).asNumber, 3, "the finished round is counted")
        XCTAssertEqual(v.lookup([.key("time")]).displayString, "05:00")
    }

    func testPomodoroRunningShowsRemainingTimeAndProgress() async throws {
        let state = try tempState()
        let end = Int(Date().timeIntervalSince1970) + 750   // half of a 25 minute round left
        try "focus 1 \(end) 750 0\n".write(to: state.appendingPathComponent("deskwidgets-pomodoro"), atomically: true, encoding: .utf8)
        let output = try await pomodoro("pomodoro", state: state)
        let v = try XCTUnwrap(output)
        XCTAssertEqual(v.lookup([.key("percent")]).asNumber, 50)
        XCTAssertTrue(["12:30", "12:29"].contains(v.lookup([.key("time")]).displayString), v.lookup([.key("time")]).displayString)
    }

    func testPomodoroControlRejectsUnknownCommands() async throws {
        do {
            _ = try await pomodoro("pomodoro-control", arguments: ["sideways"], state: try tempState())
            XCTFail("must fail")
        } catch ScriptError.failed(let code, _) {
            XCTAssertEqual(code, 2)
        }
    }

    // MARK: Notes

    private func notes(_ script: String, in dir: URL) async throws -> TemplateValue? {
        var env = ScriptEnvironment.make(widgetName: "notes", configDirectory: dir)
        env["LANG"] = "en_US.UTF-8"
        let result = try await ScriptRunner.run(ScriptRequest(
            executable: Self.widgets.appendingPathComponent("scripts/\(script).sh"), arguments: [],
            workingDirectory: Self.widgets, environment: env))
        return result.stdout.isEmpty ? nil : try OutputParser.parse(result.stdout, format: .json)
    }

    func testNotesListsOpenTasksAndCountsThem() async throws {
        let dir = try tempState()
        try "# heading\n- [ ] one \"quoted\" \\ slash\n- [x] two\n  - [ ] three\nplain line\n- [X] four\n".write(
            to: dir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        let output = try await notes("notes", in: dir)
        let v = try XCTUnwrap(output)
        XCTAssertEqual(v.lookup([.key("open")]).asNumber, 2)
        XCTAssertEqual(v.lookup([.key("done")]).asNumber, 2)
        XCTAssertEqual(v.lookup([.key("more")]).asNumber, 0)
        XCTAssertEqual(v.lookup([.key("list")]).displayString, "○ one \"quoted\" \\ slash\n○ three")
    }

    func testNotesShowsSixTasksAndSaysHowManyAreHidden() async throws {
        let dir = try tempState()
        let lines = (1...9).map { "- [ ] task \($0)" }.joined(separator: "\n")
        try lines.write(to: dir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        let output = try await notes("notes", in: dir)
        let v = try XCTUnwrap(output)
        XCTAssertEqual(v.lookup([.key("open")]).asNumber, 9)
        XCTAssertEqual(v.lookup([.key("more")]).asNumber, 3)
        let rows = v.lookup([.key("list")]).displayString.split(separator: "\n")
        XCTAssertEqual(rows.count, 7)
        XCTAssertEqual(rows.last, "+ 3 more")
    }

    func testNotesCreatesASampleFileWhenMissingAndNeverDestroysAnExistingOne() async throws {
        let dir = try tempState()
        let file = dir.appendingPathComponent("notes.txt")
        let output = try await notes("notes", in: dir)
        XCTAssertGreaterThan(try XCTUnwrap(output).lookup([.key("open")]).asNumber ?? 0, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        try "- [ ] mine\n".write(to: file, atomically: true, encoding: .utf8)
        _ = try await notes("notes", in: dir)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "- [ ] mine\n", "reading never rewrites your file")
    }

    func testNotesDoneTicksOnlyTheFirstOpenTask() async throws {
        let dir = try tempState()
        let file = dir.appendingPathComponent("notes.txt")
        try "# list\n- [x] old\n- [ ] first\n  - [ ] second\nlast line\n".write(to: file, atomically: true, encoding: .utf8)
        _ = try await notes("notes-done", in: dir)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "# list\n- [x] old\n- [x] first\n  - [ ] second\nlast line\n")
        let output = try await notes("notes", in: dir)
        XCTAssertEqual(try XCTUnwrap(output).lookup([.key("open")]).asNumber, 1)
    }

    // MARK: Network and disk

    func testNetworkReportsSpeedsAndDiskAndSecondRunHasRates() async throws {
        let state = try tempState()
        var env = ScriptEnvironment.make(widgetName: "network", configDirectory: Self.widgets)
        env["TMPDIR"] = state.path
        func run() async throws -> TemplateValue {
            let result = try await ScriptRunner.run(ScriptRequest(
                executable: Self.widgets.appendingPathComponent("scripts/network.sh"), arguments: [],
                workingDirectory: Self.widgets, environment: env))
            return try OutputParser.parse(result.stdout, format: .json)
        }
        let first = try await run()
        if first.lookup([.key("error")]) != .null { return }   // no network on this machine: the script says so
        XCTAssertEqual(first.lookup([.key("down")]).displayString, "0 B/s", "the first reading has nothing to compare with")
        try await Task.sleep(nanoseconds: 1_200_000_000)
        let second = try await run()
        XCTAssertFalse(second.lookup([.key("interface")]).displayString.isEmpty)
        XCTAssertTrue(second.lookup([.key("down")]).displayString.hasSuffix("/s"))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(second.lookup([.key("down_bytes")]).asNumber), 0)
        let percent = try XCTUnwrap(second.lookup([.key("disk"), .key("percent")]).asNumber)
        XCTAssertTrue((0...100).contains(percent))
        XCTAssertGreaterThan(try XCTUnwrap(second.lookup([.key("disk"), .key("free_gb")]).asNumber), 0)
    }

    // MARK: Photo of the day (parsing only: no network in tests)

    private func photoOfTheDay(stdin: String, in dir: URL) throws -> TemplateValue {
        let process = Process()
        process.executableURL = Self.widgets.appendingPathComponent("scripts/photo-of-the-day.sh")
        process.arguments = ["--stdin"]
        process.currentDirectoryURL = dir
        process.environment = ["PATH": "/usr/bin:/bin", "POTD_NO_DOWNLOAD": "1", "DAY": "2026-01-02"]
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

    func testPhotoOfTheDayReadsTheFeedAndCreditsTheAuthor() throws {
        let dir = try tempState()
        let feed = #"{"image":{"title":"File:x.jpg","thumbnail":{"source":"https://example.org/x.jpg"},"description":{"text":"A \"quoted\" kingfisher"},"artist":{"text":"Jane Roe"},"license":{"type":"CC BY-SA 4.0"}}}"#
        let v = try photoOfTheDay(stdin: feed, in: dir)
        XCTAssertEqual(v.lookup([.key("image")]).displayString, "images/potd/2026-01-02.jpg")
        XCTAssertEqual(v.lookup([.key("title")]).displayString, "A \"quoted\" kingfisher")
        XCTAssertEqual(v.lookup([.key("credit")]).displayString, "Photo: Jane Roe, CC BY-SA 4.0")
    }

    func testPhotoOfTheDayWithoutAnImageSaysSo() throws {
        let v = try photoOfTheDay(stdin: #"{"tfa":{}}"#, in: try tempState())
        XCTAssertEqual(v.lookup([.key("error")]).displayString, "no picture today")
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

    private func wttrAt(_ time: String, code: String = "113") -> String {
        #"{"current_condition":[{"temp_C":"11","FeelsLikeC":"9","humidity":"55","windspeedKmph":"12","weatherCode":"\#(code)","localObsDateTime":"2026-12-15 \#(time)","weatherDesc":[{"value":"Clear"}]}],"weather":[{"astronomy":[{"sunrise":"07:03 AM","sunset":"04:40 PM"}]}]}"#
    }

    func testWeatherKnowsNightAndColorsTheCard() throws {
        let night = try weather(stdin: wttrAt("07:12 PM"))
        XCTAssertEqual(night.lookup([.key("night")]), .bool(true))
        XCTAssertEqual(night.lookup([.key("icon")]), .string("moon.stars.fill"))
        let early = try weather(stdin: wttrAt("05:30 AM", code: "116"))
        XCTAssertEqual(early.lookup([.key("icon")]), .string("cloud.moon.fill"))
        let day = try weather(stdin: wttrAt("12:00 PM"))
        XCTAssertEqual(day.lookup([.key("night")]), .bool(false))
        XCTAssertEqual(day.lookup([.key("icon")]), .string("sun.max.fill"))
        XCTAssertNotEqual(day.lookup([.key("top")]), night.lookup([.key("top")]))
        for value in [night, day] {
            for key in ["top", "bottom"] {
                guard case .string(let color) = value.lookup([.key(key)]) else { return XCTFail(key) }
                XCTAssertNotNil(color.range(of: "^#[0-9A-F]{8}$", options: .regularExpression), color)
            }
        }
    }

    func testWeatherNightFromUTCObservationAndLongitude() throws {
        // What wttr.in really sends: the observation in UTC, sunrise and sunset in the city's time.
        func naples(_ utc: String) -> String {
            #"{"current_condition":[{"temp_C":"11","FeelsLikeC":"9","humidity":"55","windspeedKmph":"12","weatherCode":"113","observation_time":"\#(utc)","weatherDesc":[{"value":"Clear"}]}],"nearest_area":[{"longitude":"14.250"}],"weather":[{"astronomy":[{"sunrise":"07:20 AM","sunset":"04:36 PM"}]}]}"#
        }
        XCTAssertEqual(try weather(stdin: naples("05:32 PM")).lookup([.key("night")]), .bool(true))
        XCTAssertEqual(try weather(stdin: naples("11:00 AM")).lookup([.key("night")]), .bool(false))
        XCTAssertEqual(try weather(stdin: naples("05:00 AM")).lookup([.key("night")]), .bool(true))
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
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: widgets.appendingPathComponent("system-gauges/scripts/system.sh").path))

        try "# mine\n".write(to: widgets.appendingPathComponent("system-gauges/widget.yaml"), atomically: true, encoding: .utf8)
        let second = try install(["system-gauges"])
        XCTAssertTrue(second.contains("already installed"))
        XCTAssertEqual(try String(contentsOf: widgets.appendingPathComponent("system-gauges/widget.yaml"), encoding: .utf8), "# mine\n")

        _ = try install(["slideshow"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: widgets.appendingPathComponent("slideshow/images/slideshow/marmolada.jpg").path),
                      "a widget's photos are installed with it")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: widgets.appendingPathComponent("slideshow/scripts/slideshow-step.sh").path),
                      "button scripts are installed too")

        _ = try install([])  // everything
        XCTAssertEqual(WidgetLayout.files(in: widgets).count, try exampleFiles().count)
        XCTAssertEqual(try WidgetParser.parse(file: widgets.appendingPathComponent("notes/widget.yaml")),
                       try XCTUnwrap(WidgetTemplate.all.first { $0.id == "notes" }).definition())
    }

    // MARK: Setups (several widgets that look good together)

    private static let setups = root.appendingPathComponent("Examples/setups")

    private func setupFolders() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: Self.setups, includingPropertiesForKeys: nil)
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    func testEverySetupIsValidAndUsesScriptsThatShip() throws {
        let folders = try setupFolders()
        XCTAssertFalse(folders.isEmpty)
        let exampleNames = Set(try exampleFiles().map { $0.deletingPathExtension().lastPathComponent })
        var names = Set<String>()
        for folder in folders {
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "yaml" }
            XCTAssertGreaterThanOrEqual(files.count, 3, "\(folder.lastPathComponent) is a set of widgets")
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("README.md").path))
            for file in files {
                let definition = try WidgetParser.parse(file: file)
                let name = file.deletingPathExtension().lastPathComponent
                XCTAssertEqual(definition.name, name)
                XCTAssertTrue(names.insert(name).inserted, "duplicate \(name)")
                XCTAssertFalse(exampleNames.contains(name), "\(name) would clash with an example widget")
                let text = try String(contentsOf: file, encoding: .utf8)
                XCTAssertEqual(SuspiciousPatternScanner.scan(text).count, 0)
                // every script it mentions is one of the shipped example scripts, and is executable
                let scripts = text.components(separatedBy: "./scripts/").dropFirst().map {
                    String($0.prefix { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" })
                }
                // a widget without a script must be one that is interactive by itself (a field or a folder),
                // or one that follows the clock
                if scripts.isEmpty { XCTAssertTrue(definition.layout.isInteractive || definition.layout.followsTheClock, "\(name) has neither a script nor anything to use") }
                for script in scripts {
                    XCTAssertTrue(FileManager.default.isExecutableFile(atPath: Self.widgets.appendingPathComponent("scripts/\(script)").path), script)
                }
            }
        }
    }

    func testInstallingASetupCopiesItsWidgetsScriptsAndPhotos() throws {
        let config = FileManager.default.temporaryDirectory.appendingPathComponent("dw-setup-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: config) }
        func install(_ arguments: [String]) throws -> (status: Int32, output: String) {
            let process = Process()
            process.executableURL = Self.root.appendingPathComponent("Examples/install.sh")
            process.arguments = arguments
            process.environment = ["XDG_CONFIG_HOME": config.path, "PATH": "/usr/bin:/bin"]
            let out = Pipe(), err = Pipe()
            process.standardOutput = out
            process.standardError = err
            try process.run()
            let data = out.fileHandleForReading.readDataToEndOfFile() + err.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }
        let unknown = try install(["--setup", "nope"])
        XCTAssertEqual(unknown.status, 1)
        XCTAssertTrue(unknown.output.contains("available: calm"), unknown.output)

        let result = try install(["--setup", "calm"])
        XCTAssertEqual(result.status, 0)
        let widgets = config.appendingPathComponent("deskwidgets/widgets")
        for name in ["calm-clock", "calm-photo", "calm-vitals", "calm-music"] {
            let file = WidgetLayout.file(for: name, in: widgets)
            let definition = try WidgetParser.parse(file: file)
            for script in definition.scriptPaths {
                XCTAssertTrue(FileManager.default.isExecutableFile(
                    atPath: file.deletingLastPathComponent().appendingPathComponent(script).path), "\(name): \(script)")
            }
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: widgets.appendingPathComponent("calm-photo/images/slideshow/marmolada.jpg").path),
                      "the photos of slideshow.sh come along")

        try "# mine\n".write(to: widgets.appendingPathComponent("calm-clock/widget.yaml"), atomically: true, encoding: .utf8)
        let again = try install(["--setup", "calm"])
        XCTAssertTrue(again.output.contains("skip   calm-clock (already installed)"))
        XCTAssertEqual(try String(contentsOf: widgets.appendingPathComponent("calm-clock/widget.yaml"), encoding: .utf8), "# mine\n")
    }
}
