import XCTest
import WidgetCore
@testable import WidgetRuntime

@MainActor
final class ConsoleSessionTests: XCTestCase {
    private func session(_ folder: TempFolder, timeout: TimeInterval = 10) -> ConsoleSession {
        ConsoleSession(spec: ConsoleSpec(path: folder.url.path, timeout: timeout),
                       environment: ["PATH": "/usr/bin:/bin", "HOME": folder.url.path])
    }

    private func run(_ session: ConsoleSession, _ command: String) async {
        session.run(command)
        let done = await waitUntil { !session.isRunning }
        XCTAssertTrue(done, command)
    }

    func testACommandShowsWhatItPrintsAndItsErrors() async throws {
        let folder = try TempFolder()
        let session = session(folder)
        await run(session, "echo out; echo problem >&2")
        XCTAssertTrue(session.transcript.contains("$ echo out; echo problem >&2\nout\nproblem\n"), session.transcript)
    }

    func testTheFolderCarriesOverAndAFailureShowsItsStatus() async throws {
        let folder = try TempFolder()
        try FileManager.default.createDirectory(at: folder.url.appendingPathComponent("inner"), withIntermediateDirectories: true)
        let session = session(folder)
        await run(session, "cd inner")
        XCTAssertEqual(session.directory.lastPathComponent, "inner")
        await run(session, "pwd; exit 3")
        XCTAssertTrue(session.transcript.contains("/inner\n[exit 3]"), session.transcript)
    }

    func testStopAndTimeoutKeepWhatWasPrinted() async throws {
        let folder = try TempFolder()
        let stopped = session(folder)
        stopped.run("echo first; sleep 30")
        let printed = await waitUntil { stopped.transcript.contains("\nfirst") }
        XCTAssertTrue(printed, "output shows while the command runs")
        stopped.stop()
        let done = await waitUntil { !stopped.isRunning }
        XCTAssertTrue(done)
        XCTAssertTrue(stopped.transcript.contains("first\n[^C]"), stopped.transcript)

        let slow = session(folder, timeout: 1)
        await run(slow, "echo first; sleep 30")
        XCTAssertTrue(slow.transcript.contains("first"), slow.transcript)
        XCTAssertTrue(slow.transcript.contains("took longer than"), slow.transcript)
    }

    func testClearAndHistory() async throws {
        let folder = try TempFolder()
        let session = session(folder)
        await run(session, "echo a")
        session.run("clear")
        XCTAssertEqual(session.transcript, "")
        XCTAssertEqual(session.history, ["echo a", "clear"])
    }

    func testAMissingFolderFallsBackToHome() async throws {
        let session = ConsoleSession(spec: ConsoleSpec(path: "/nowhere/at/all"), environment: ["PATH": "/usr/bin:/bin"])
        await run(session, "echo a")
        XCTAssertTrue(session.transcript.contains("\na\n"), session.transcript)
        XCTAssertEqual(session.directory.path, NSHomeDirectory())
    }

    func testTerminalCodesAreRemoved() {
        XCTAssertEqual(ConsoleText.clean("\u{1B}[31mred\u{1B}[0m\r\n10%\r100%\n"), "red\n100%\n")
    }
}
