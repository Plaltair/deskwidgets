import SwiftUI
import WidgetCore

/// One widget about to be shared: what goes into the package, and what says who made it.
@MainActor
final class ExportModel: ObservableObject {
    let widgetFile: URL
    @Published private(set) var package: WidgetPackage
    /// Files added by hand, by their path in the widgets folder.
    @Published private(set) var extraFiles: [String] = []
    @Published var description = ""
    @Published var author = ""
    @Published var errorMessage: String?

    init(widgetFile: URL) throws {
        self.widgetFile = widgetFile
        package = try WidgetPackage(widgetFile: widgetFile)
    }

    /// Adds files the widget does not name, such as a helper one of its scripts reads.
    func add(_ urls: [URL]) {
        let root = widgetFile.deletingLastPathComponent().standardizedFileURL.path + "/"
        var paths = extraFiles
        for url in urls {
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(root) else {
                errorMessage = WidgetPackageError.notInFolder(url.lastPathComponent).localizedDescription
                return
            }
            let relative = String(path.dropFirst(root.count))
            if !paths.contains(relative) { paths.append(relative) }
        }
        rebuild(paths)
    }

    func remove(_ path: String) { rebuild(extraFiles.filter { $0 != path }) }

    private func rebuild(_ paths: [String]) {
        do {
            package = try WidgetPackage(widgetFile: widgetFile, extraFiles: paths)
            extraFiles = paths
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The package as shown, with what the user wrote about it.
    func archive() throws -> Data {
        var result = package
        func text(_ value: String) -> String? {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        result.manifest = PackageManifest(description: text(description), author: text(author))
        return try result.archive()
    }
}

struct ExportView: View {
    @ObservedObject var model: ExportModel
    let onAddFiles: () -> Void
    let onExport: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.package.definition.name).font(.title2.bold())
                TextField(L("Description (optional)"), text: $model.description)
                TextField(L("Author (optional)"), text: $model.author)
            }
            .textFieldStyle(.roundedBorder)
            .padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Label(L("Whoever gets the file can read everything in it. Look for your city, keys and personal paths."),
                          systemImage: "eye")
                        .font(.callout.weight(.semibold))
                    PackageContents.list(L("Check these lines"), model.package.personalLines)
                    PackageContents(review: model.package.review, widgetText: model.package.widgetText)
                    extras
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                if let message = model.errorMessage {
                    Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(L("Cancel"), action: onClose).keyboardShortcut(.cancelAction)
                Button(L("Export…"), action: onExport)
            }
            .padding(12)
        }
        .frame(minWidth: 520, minHeight: 420)
    }

    private var extras: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(model.extraFiles, id: \.self) { path in
                HStack {
                    Text(verbatim: path).font(.system(.callout, design: .monospaced))
                    Button { model.remove(path) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help(L("Leave it out"))
                }
            }
            Button(L("Add Files…"), action: onAddFiles)
                .help(L("Files the widget does not name, such as one a script reads"))
        }
    }
}
