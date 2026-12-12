import Darwin
import Foundation

/// Everything needed to run one script.
public struct ScriptRequest: Sendable {
    public var executable: URL
    public var arguments: [String]
    public var workingDirectory: URL
    public var environment: [String: String]
    public var timeout: TimeInterval
    /// Maximum bytes accepted on stdout. The process is killed when it is exceeded.
    public var maxOutputBytes: Int
    /// Called with each piece of stdout as it arrives, on a background thread.
    public var onOutput: (@Sendable (Data) -> Void)?

    public init(executable: URL, arguments: [String] = [], workingDirectory: URL,
                environment: [String: String], timeout: TimeInterval = 5, maxOutputBytes: Int = 1_048_576,
                onOutput: (@Sendable (Data) -> Void)? = nil) {
        self.onOutput = onOutput
        self.executable = executable
        self.arguments = arguments
        self.workingDirectory = workingDirectory
        self.environment = environment
        self.timeout = timeout
        self.maxOutputBytes = maxOutputBytes
    }
}

public struct ScriptResult: Sendable {
    public var stdout: Data
    public var stderr: String
    public var exitCode: Int32
}

/// Why a script run did not produce output.
public enum ScriptError: Error, Equatable, LocalizedError, Sendable {
    case notFound(String)
    case notExecutable(String)
    case launchFailed(String)
    case timedOut(TimeInterval)
    case outputTooLarge(limit: Int)
    case failed(exitCode: Int32, stderr: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notFound(let p): return "script not found: \(p)"
        case .notExecutable(let p): return "script is not executable (run: chmod +x \(p))"
        case .launchFailed(let why): return "could not start the script: \(why)"
        case .timedOut(let t): return "the script took longer than \(timeoutText(t)) and was stopped"
        case .outputTooLarge(let limit): return "the script printed more than \(limit) bytes and was stopped"
        case .failed(let code, let stderr):
            let detail = stderr.split(separator: "\n").first.map { ": \($0)" } ?? ""
            return "the script exited with status \(code)\(detail)"
        case .cancelled: return "cancelled"
        }
    }
}

private func timeoutText(_ t: TimeInterval) -> String { t == t.rounded() ? "\(Int(t))s" : "\(t)s" }

/// Runs scripts without blocking the caller.
///
/// Each script is started with `posix_spawn` in its **own process group**, so that on timeout,
/// cancellation or when the script exits, every process it started is killed too. (`Process`
/// cannot do this: it offers no way to create a process group.) Descendants that outlive the
/// script are therefore terminated when it exits: widget scripts must not daemonize. A process that leaves
/// the group anyway (`setsid`) is out of reach, so the run stops waiting for its output shortly after the
/// script has ended, instead of waiting for that process to close it.
public enum ScriptRunner {
    public static func run(_ request: ScriptRequest) async throws -> ScriptResult {
        let execution = Execution(request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                execution.start(continuation)
            }
        } onCancel: {
            execution.cancel()
        }
    }
}

/// Builds the clean, documented environment scripts run in.
public enum ScriptEnvironment {
    /// `PATH` includes the Homebrew locations because apps launched from Finder get a minimal one.
    public static let defaultPath = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    public static func make(widgetName: String, configDirectory: URL,
                            base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var env: [String: String] = [
            "PATH": defaultPath,
            "HOME": base["HOME"] ?? NSHomeDirectory(),
            "USER": base["USER"] ?? NSUserName(),
            "LANG": base["LANG"] ?? "en_US.UTF-8",
            "TMPDIR": base["TMPDIR"] ?? NSTemporaryDirectory(),
            "DESKWIDGETS_WIDGET_NAME": widgetName,
            "DESKWIDGETS_CONFIG_DIR": configDirectory.path,
        ]
        if let tz = base["TZ"] { env["TZ"] = tz }
        return env
    }
}

// MARK: - Implementation

private final class Execution: @unchecked Sendable {
    private let request: ScriptRequest
    private let lock = NSLock()
    private var pid: pid_t = 0
    private var reaped = false
    private var timedOut = false
    private var tooLarge = false
    private var cancelled = false
    private var started = false
    /// Set when the script has ended: after this moment its output is no longer awaited.
    private var drainDeadline: DispatchTime?
    private static let drainGrace = DispatchTimeInterval.milliseconds(500)
    private var stdoutData = Data()
    private var stderrData = Data()
    private let stderrLimit = 64 * 1024

    init(_ request: ScriptRequest) { self.request = request }

    func cancel() {
        lock.lock()
        cancelled = true
        let running = started && !reaped
        lock.unlock()
        if running { killGroup() }
    }

    private func killGroup() {
        lock.lock()
        defer { lock.unlock() }
        if pid > 0, !reaped { killpg(pid, SIGKILL) }
    }

    func start(_ continuation: CheckedContinuation<ScriptResult, Error>) {
        let path = request.executable.path
        lock.lock()
        let alreadyCancelled = cancelled
        lock.unlock()
        if alreadyCancelled { return continuation.resume(throwing: ScriptError.cancelled) }
        guard FileManager.default.fileExists(atPath: path) else {
            return continuation.resume(throwing: ScriptError.notFound(path))
        }
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return continuation.resume(throwing: ScriptError.notExecutable(path))
        }

        var outPipe: [Int32] = [0, 0]
        var errPipe: [Int32] = [0, 0]
        guard pipe(&outPipe) == 0 else { return continuation.resume(throwing: ScriptError.launchFailed("pipe: \(errnoText())")) }
        guard pipe(&errPipe) == 0 else {
            close(outPipe[0]); close(outPipe[1])
            return continuation.resume(throwing: ScriptError.launchFailed("pipe: \(errnoText())"))
        }

        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)
        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, outPipe[1], 1)
        posix_spawn_file_actions_adddup2(&actions, errPipe[1], 2)
        posix_spawn_file_actions_addchdir_np(&actions, request.workingDirectory.path)

        var defaultSignals = sigset_t()
        sigfillset(&defaultSignals)
        var noSignalsBlocked = sigset_t()
        sigemptyset(&noSignalsBlocked)
        posix_spawnattr_setsigdefault(&attributes, &defaultSignals)
        posix_spawnattr_setsigmask(&attributes, &noSignalsBlocked)
        posix_spawnattr_setpgroup(&attributes, 0)
        // CLOEXEC_DEFAULT: the child gets only the descriptors set up above.
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_CLOEXEC_DEFAULT
        posix_spawnattr_setflags(&attributes, Int16(flags))

        var argv: [UnsafeMutablePointer<CChar>?] = ([path] + request.arguments).map { strdup($0) } + [nil]
        var envp: [UnsafeMutablePointer<CChar>?] = request.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            argv.forEach { free($0) }
            envp.forEach { free($0) }
        }

        var child: pid_t = 0
        let status = posix_spawn(&child, path, &actions, &attributes, &argv, &envp)
        close(outPipe[1])
        close(errPipe[1])
        guard status == 0 else {
            close(outPipe[0]); close(errPipe[0])
            return continuation.resume(throwing: ScriptError.launchFailed(String(cString: strerror(status))))
        }

        lock.lock()
        pid = child
        started = true
        let cancelNow = cancelled
        lock.unlock()
        if cancelNow { killGroup() }

        let readers = DispatchGroup()
        readers.enter()
        Thread.detachNewThread { [self] in
            defer { close(outPipe[0]); readers.leave() }
            drain(outPipe[0], isStdout: true)
        }
        readers.enter()
        Thread.detachNewThread { [self] in
            defer { close(errPipe[0]); readers.leave() }
            drain(errPipe[0], isStdout: false)
        }

        let timeoutItem = DispatchWorkItem { [self] in
            lock.lock()
            timedOut = true
            lock.unlock()
            killGroup()
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + request.timeout, execute: timeoutItem)

        Thread.detachNewThread { [self] in
            // Wait for exit without reaping, so the group id cannot be reused before we kill leftovers.
            var info = siginfo_t()
            while waitid(P_PID, id_t(child), &info, WEXITED | WNOWAIT) < 0, errno == EINTR {}
            lock.lock()
            killpg(child, SIGKILL)
            reaped = true
            drainDeadline = .now() + Self.drainGrace
            lock.unlock()
            var waitStatus: Int32 = 0
            while waitpid(child, &waitStatus, 0) < 0, errno == EINTR {}
            readers.wait()
            timeoutItem.cancel()
            continuation.resume(with: outcome(waitStatus))
        }
    }

    private func drain(_ fd: Int32, isStdout: Bool) {
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            lock.lock()
            let deadline = drainDeadline
            lock.unlock()
            if let deadline, DispatchTime.now() >= deadline { return }
            // Wait a little at a time, so the deadline is seen even when nothing arrives.
            var waiting = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&waiting, 1, 100)
            if ready == 0 || (ready < 0 && errno == EINTR) { continue }
            if ready < 0 { return }
            let n = read(fd, &buffer, buffer.count)
            if n < 0 {
                if errno == EINTR { continue }
                return
            }
            if n == 0 { return }
            lock.lock()
            if isStdout {
                stdoutData.append(buffer, count: n)
                if stdoutData.count > request.maxOutputBytes {
                    tooLarge = true
                    stdoutData = Data()
                    lock.unlock()
                    killGroup()
                    return
                }
            } else if stderrData.count < stderrLimit {
                stderrData.append(buffer, count: min(n, stderrLimit - stderrData.count))
            }
            lock.unlock()
            if isStdout { request.onOutput?(Data(buffer[0..<n])) }
        }
    }

    private func outcome(_ waitStatus: Int32) -> Result<ScriptResult, Error> {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { return .failure(ScriptError.cancelled) }
        if timedOut { return .failure(ScriptError.timedOut(request.timeout)) }
        if tooLarge { return .failure(ScriptError.outputTooLarge(limit: request.maxOutputBytes)) }
        let signal = waitStatus & 0x7f
        let code: Int32 = signal == 0 ? (waitStatus >> 8) & 0xff : 128 + signal
        let stderr = String(decoding: stderrData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if code != 0 { return .failure(ScriptError.failed(exitCode: code, stderr: stderr)) }
        return .success(ScriptResult(stdout: stdoutData, stderr: stderr, exitCode: code))
    }

    private func errnoText() -> String { String(cString: strerror(errno)) }
}
