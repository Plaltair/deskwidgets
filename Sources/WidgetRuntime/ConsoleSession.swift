import Foundation
import WidgetCore

/// What a console shows and what it is doing: one per console on the desktop.
///
/// Each command runs in its own `zsh` login shell, so only the current folder carries over from one command
/// to the next. There is no keyboard input while it runs: programs that ask for it (`sudo`, `vim`) stop with an error.
@MainActor
public final class ConsoleSession: ObservableObject {
    /// Everything shown: the commands typed and what they printed.
    @Published public private(set) var transcript = ""
    /// The folder the next command runs in.
    @Published public private(set) var directory: URL
    @Published public private(set) var isRunning = false
    /// The commands typed, oldest first.
    public private(set) var history: [String] = []

    private let spec: ConsoleSpec
    private let environment: [String: String]
    private var task: Task<Void, Never>?

    public init(spec: ConsoleSpec, environment: [String: String]) {
        self.spec = spec
        var environment = environment
        environment["TERM"] = "dumb"
        self.environment = environment
        directory = URL(fileURLWithPath: (spec.path as NSString).expandingTildeInPath, isDirectory: true)
    }

    /// The current folder as a prompt shows it.
    public var directoryName: String { (directory.path as NSString).abbreviatingWithTildeInPath }

    /// Runs what the user typed. Ignored while another command is running.
    public func run(_ line: String) {
        let command = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty, !isRunning else { return }
        history.append(command)
        if history.count > 100 { history.removeFirst() }
        if command == "clear" {
            transcript = ""
            return
        }
        // The folder may be gone (removed, renamed, or wrong in the widget file): start from home instead.
        var isFolder: ObjCBool = false
        if !FileManager.default.fileExists(atPath: directory.path, isDirectory: &isFolder) || !isFolder.boolValue {
            directory = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        }
        let before = transcript + "\(directoryName) $ \(command)\n"
        transcript = ConsoleText.trimmed(before)
        isRunning = true
        let output = ConsoleOutput()
        // The trailer tells which folder the command ended in, even when it ends with `exit`.
        let script = "exec 2>&1\ntrap 'printf \"\\036%s\" \"$PWD\"' EXIT\neval \"$1\""
        let request = ScriptRequest(
            executable: URL(fileURLWithPath: "/bin/zsh"),
            arguments: ["-l", "-c", script, "console", command],
            workingDirectory: directory,
            environment: environment,
            timeout: spec.timeout,
            onOutput: { [weak self] data in
                output.append(data)
                Task { @MainActor in
                    guard let self, self.isRunning else { return }
                    self.transcript = ConsoleText.trimmed(before + ConsoleText.split(output.data).text)
                }
            })
        task = Task { [weak self] in
            var note: String?
            do {
                _ = try await ScriptRunner.run(request)
            } catch ScriptError.failed(let code, _) {
                note = "exit \(code)"
            } catch ScriptError.cancelled {
                note = "^C"
            } catch is CancellationError {
                note = "^C"
            } catch {
                note = error.localizedDescription
            }
            self?.finish(before: before, output: output.data, note: note)
        }
    }

    /// Stops the running command and every process it started.
    public func stop() { task?.cancel() }

    private func finish(before: String, output: Data, note: String?) {
        let parts = ConsoleText.split(output)
        var text = before + parts.text
        if !text.hasSuffix("\n") { text += "\n" }
        if let note { text += "[\(note)]\n" }
        transcript = ConsoleText.trimmed(text)
        if let path = parts.directory { directory = URL(fileURLWithPath: path, isDirectory: true) }
        isRunning = false
    }
}

/// The output of the running command, filled from the thread that reads it.
private final class ConsoleOutput: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()

    var data: Data {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ more: Data) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(more)
        // Only the end is ever shown.
        if storage.count > 200_000 { storage = Data(storage.suffix(100_000)) }
    }
}

/// Turns what a command printed into the text a console shows.
enum ConsoleText {
    static let maxLines = 500

    /// The text without the trailer, and the folder the trailer names.
    static func split(_ data: Data) -> (text: String, directory: String?) {
        var body = String(decoding: data, as: UTF8.self)
        var directory: String?
        if let mark = body.lastIndex(of: "\u{1E}") {
            let path = String(body[body.index(after: mark)...])
            if path.hasPrefix("/") { directory = path }
            body = String(body[..<mark])
        }
        return (clean(body), directory)
    }

    /// Without colors and other terminal codes, and with progress lines (`\r`) showing their last state.
    static func clean(_ text: String) -> String {
        let plain = text
            .replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]|\u{1B}\\][^\u{07}]*\u{07}|\u{1B}[@-_]", with: "",
                                  options: .regularExpression)
            .replacingOccurrences(of: "\r\n", with: "\n")
        return plain.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in String(line.split(separator: "\r").last ?? "") }
            .joined(separator: "\n")
    }

    static func trimmed(_ text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count > maxLines else { return text }
        return lines.suffix(maxLines).joined(separator: "\n")
    }
}
