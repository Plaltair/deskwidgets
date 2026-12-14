import SwiftUI
import WidgetCore
import WidgetRuntime

/// A small shell (see ``ConsoleSpec``). In previews there is nothing to type into: nothing can run there.
struct ConsoleNodeView: View {
    let spec: ConsoleSpec
    let context: RenderContext
    @StateObject private var session: ConsoleSession
    @State private var line = ""
    /// Position in the history while going through it with the arrows; `nil` when typing a new line.
    @State private var recalled: Int?

    init(spec: ConsoleSpec, context: RenderContext) {
        self.spec = spec
        self.context = context
        let folder = context.widgetFile?.deletingLastPathComponent() ?? FileManager.default.homeDirectoryForCurrentUser
        _session = StateObject(wrappedValue: ConsoleSession(
            spec: spec,
            environment: ScriptEnvironment.make(widgetName: context.widgetFile.map(Self.widgetName) ?? "console",
                                                configDirectory: context.widgetFile.map(WidgetLayout.configDirectory) ?? folder.deletingLastPathComponent())))
    }

    private static func widgetName(_ file: URL) -> String {
        WidgetLayout.hasOwnFolder(file) ? file.deletingLastPathComponent().lastPathComponent
            : file.deletingPathExtension().lastPathComponent
    }

    private var font: Font { .system(size: spec.size * context.theme.fontScale, design: .monospaced) }
    private var isLive: Bool { context.perform != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(session.transcript)
                            .font(font)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(height: 1).id("end")
                    }
                }
                .frame(height: Double(spec.rows) * spec.size * context.theme.fontScale * 1.3)
                .onChange(of: session.transcript) { proxy.scrollTo("end", anchor: .bottom) }
            }
            HStack(spacing: 6) {
                Text(verbatim: "\(session.directoryName) $")
                    .font(font)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .frame(maxWidth: 150, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                TextField(L("Type a command"), text: $line)
                    .textFieldStyle(.plain)
                    .font(font)
                    .disabled(!isLive)
                    .onSubmit(submit)
                    .onKeyPress(.upArrow) { recall(-1) }
                    .onKeyPress(.downArrow) { recall(1) }
                    .accessibilityLabel(Text(L("Command")))
                if session.isRunning {
                    Button { session.stop() } label: { Image(systemName: "stop.circle.fill") }
                        .buttonStyle(.plain)
                        .help(L("Stop the command"))
                        .accessibilityLabel(Text(L("Stop the command")))
                }
            }
        }
        .frame(idealWidth: 380, maxWidth: .infinity)
        .onDisappear { session.stop() }
    }

    private func submit() {
        guard isLive, !session.isRunning else { return }
        session.run(line)
        line = ""
        recalled = nil
    }

    private func recall(_ step: Int) -> KeyPress.Result {
        let history = session.history
        guard !history.isEmpty else { return .ignored }
        let next = (recalled ?? history.count) + step
        if next >= history.count {
            recalled = nil
            line = ""
        } else {
            recalled = max(0, next)
            line = history[max(0, next)]
        }
        return .handled
    }
}
