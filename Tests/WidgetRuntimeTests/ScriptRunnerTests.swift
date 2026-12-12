import XCTest
@testable import WidgetRuntime

final class ScriptRunnerTests: XCTestCase {
    private func request(_ folder: TempFolder, _ script: URL, timeout: TimeInterval = 5,
                         limit: Int = 1_048_576, env: [String: String] = [:]) -> ScriptRequest {
        ScriptRequest(executable: script, workingDirectory: folder.url,
                      environment: ScriptEnvironment.defaultEnvironment.merging(env) { $1 },
                      timeout: timeout, maxOutputBytes: limit)
    }

    func testCapturesStdoutAndEnvironment() async throws {
        let folder = try TempFolder()
        let s = try folder.script("a.sh", #"echo "$DESKWIDGETS_WIDGET_NAME|$DESKWIDGETS_CONFIG_DIR|$(pwd)"; echo warn >&2"#)
        let env = ScriptEnvironment.make(widgetName: "cpu", configDirectory: URL(fileURLWithPath: "/cfg"))
        let result = try await ScriptRunner.run(ScriptRequest(executable: s, workingDirectory: folder.url, environment: env))
        let out = String(decoding: result.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertTrue(out.hasPrefix("cpu|/cfg|"))
        XCTAssertTrue(out.hasSuffix(folder.url.lastPathComponent) || out.contains(folder.url.lastPathComponent))
        XCTAssertEqual(result.stderr, "warn")
        XCTAssertEqual(result.exitCode, 0)
    }

    func testEnvironmentIsClean() async throws {
        let folder = try TempFolder()
        let s = try folder.script("a.sh", #"echo "${SECRET_TOKEN:-unset}""#)
        setenv("SECRET_TOKEN", "leak", 1)
        defer { unsetenv("SECRET_TOKEN") }
        let env = ScriptEnvironment.make(widgetName: "w", configDirectory: folder.url)
        let result = try await ScriptRunner.run(ScriptRequest(executable: s, workingDirectory: folder.url, environment: env))
        XCTAssertEqual(String(decoding: result.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines), "unset")
    }

    func testNonZeroExitIncludesStderr() async throws {
        let folder = try TempFolder()
        let s = try folder.script("a.sh", "echo boom >&2; exit 3")
        do {
            _ = try await ScriptRunner.run(request(folder, s))
            XCTFail("expected failure")
        } catch {
            XCTAssertEqual(error as? ScriptError, .failed(exitCode: 3, stderr: "boom"))
            XCTAssertTrue(error.localizedDescription.contains("status 3: boom"))
        }
    }

    func testMissingAndNonExecutable() async throws {
        let folder = try TempFolder()
        let missing = folder.url.appendingPathComponent("nope.sh")
        do { _ = try await ScriptRunner.run(request(folder, missing)); XCTFail() } catch {
            XCTAssertEqual(error as? ScriptError, .notFound(missing.path))
        }
        let plain = try folder.script("plain.sh", "echo hi", executable: false)
        do { _ = try await ScriptRunner.run(request(folder, plain)); XCTFail() } catch {
            XCTAssertEqual(error as? ScriptError, .notExecutable(plain.path))
        }
    }

    func testTimeoutKillsWholeProcessGroup() async throws {
        let folder = try TempFolder()
        let pidFile = folder.url.appendingPathComponent("child.pid").path
        let s = try folder.script("slow.sh", "sleep 60 &\necho $! > '\(pidFile)'\nsleep 60")
        let started = Date()
        do {
            _ = try await ScriptRunner.run(request(folder, s, timeout: 0.5))
            XCTFail("expected timeout")
        } catch {
            XCTAssertEqual(error as? ScriptError, .timedOut(0.5))
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        let childPID = pid_t(folder.read("child.pid").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        XCTAssertGreaterThan(childPID, 0)
        var dead = false
        for _ in 0..<60 {
            if kill(childPID, 0) != 0, errno == ESRCH { dead = true; break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertTrue(dead, "background child of the script survived the timeout")
    }

    func testBackgroundChildrenAreKilledWhenScriptExits() async throws {
        let folder = try TempFolder()
        let pidFile = folder.url.appendingPathComponent("child.pid").path
        let s = try folder.script("bg.sh", "sleep 60 >/dev/null 2>&1 &\necho $! > '\(pidFile)'\necho done")
        let started = Date()
        let result = try await ScriptRunner.run(request(folder, s))
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        XCTAssertEqual(String(decoding: result.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines), "done")
        let childPID = pid_t(folder.read("child.pid").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        var dead = false
        for _ in 0..<60 {
            if kill(childPID, 0) != 0, errno == ESRCH { dead = true; break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertTrue(dead)
    }

    /// A child that leaves the process group and keeps the output open cannot be killed with the script.
    private let detachedChild = """
        perl -MPOSIX -e 'pipe(R, W); if (fork) { close W; <R>; exit } setsid; close R; close W; sleep 6'
        """

    func testADetachedChildHoldingTheOutputDoesNotDelayTheResult() async throws {
        let folder = try TempFolder()
        let script = try folder.script("detached.sh", "echo hello\n\(detachedChild)")
        let start = Date()
        let result = try await ScriptRunner.run(request(folder, script, timeout: 10))
        XCTAssertEqual(String(decoding: result.stdout, as: UTF8.self), "hello\n")
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    func testADetachedChildDoesNotStretchTheTimeout() async throws {
        let folder = try TempFolder()
        let script = try folder.script("stuck.sh", "\(detachedChild)\nsleep 30")
        let start = Date()
        do {
            _ = try await ScriptRunner.run(request(folder, script, timeout: 1))
            XCTFail("expected a timeout")
        } catch {
            XCTAssertEqual(error as? ScriptError, .timedOut(1))
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    func testHugeOutputIsCutOff() async throws {
        let folder = try TempFolder()
        let s = try folder.script("big.sh", "yes | head -c 20000000")
        let started = Date()
        do {
            _ = try await ScriptRunner.run(request(folder, s, limit: 1000))
            XCTFail("expected outputTooLarge")
        } catch {
            XCTAssertEqual(error as? ScriptError, .outputTooLarge(limit: 1000))
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testOutputWithinLimitIsKept() async throws {
        let folder = try TempFolder()
        let s = try folder.script("ok.sh", "head -c 200000 /dev/zero | tr '\\0' 'x'")
        let result = try await ScriptRunner.run(request(folder, s, limit: 300_000))
        XCTAssertEqual(result.stdout.count, 200_000)
    }

    func testCancellationKillsScript() async throws {
        let folder = try TempFolder()
        let s = try folder.script("c.sh", "sleep 60")
        let task = Task { try await ScriptRunner.run(request(folder, s, timeout: 30)) }
        try await Task.sleep(nanoseconds: 300_000_000)
        let started = Date()
        task.cancel()
        do { _ = try await task.value; XCTFail() } catch {
            XCTAssertEqual(error as? ScriptError, .cancelled)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 3)
    }

    func testStdinIsClosed() async throws {
        let folder = try TempFolder()
        let s = try folder.script("in.sh", "cat; echo eof")
        let result = try await ScriptRunner.run(request(folder, s))
        XCTAssertEqual(String(decoding: result.stdout, as: UTF8.self), "eof\n")
    }
}

extension ScriptEnvironment {
    static var defaultEnvironment: [String: String] { ["PATH": defaultPath] }
}
