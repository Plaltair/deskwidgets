import AppKit
import ImageIO
import SwiftUI
import WidgetCore

/// Reads a folder off the main thread and again whenever the folder changes.
@MainActor
final class FolderModel: ObservableObject {
    @Published private(set) var contents: FolderContents?
    @Published private(set) var failure: String?
    private var spec: FolderSpec?
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?

    func start(_ spec: FolderSpec) {
        guard spec != self.spec else { return }
        stop()
        self.spec = spec
        reload()
        watch(spec.url)
    }

    func stop() {
        source?.cancel()
        source = nil
        pending?.cancel()
        spec = nil
    }

    /// Reads the folder again now.
    func refresh() { reload() }

    private func reload() {
        guard let spec else { return }
        Task.detached(priority: .utility) {
            let result = Result { try FolderListing.read(spec) }
            await MainActor.run { [weak self] in
                guard let self, self.spec == spec else { return }
                switch result {
                case .success(let contents): self.contents = contents; self.failure = nil
                case .failure: self.contents = nil; self.failure = L("Can't read this folder.")
                }
            }
        }
    }

    /// Follows additions, removals and renames. Bursts (a download writes many times) become one reload.
    private func watch(_ url: URL) {
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                                                              eventMask: [.write, .rename, .delete, .link], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pending?.cancel()
                let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.reload() } }
                self.pending = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }
}

/// The items of a folder, as a list or a grid. Clicking one opens it; the rest is in its context menu.
struct FolderNodeView: View {
    let spec: FolderSpec
    let context: RenderContext
    @StateObject private var model = FolderModel()
    @State private var targeted = false

    var body: some View {
        content
            .frame(minHeight: spec.drop == .copy ? 40 : nil, alignment: .topLeading)
            .modifier(DropCopy(spec: spec, targeted: $targeted, done: { model.refresh() }))
            .onAppear { model.start(spec) }
            .onChange(of: spec) { _, new in model.start(new) }
            .onDisappear { model.stop() }
    }

    private var scale: CGFloat { context.theme.fontScale }

    @ViewBuilder private var content: some View {
        if let contents = model.contents {
            if contents.entries.isEmpty {
                note(L("This folder is empty."))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    switch spec.view {
                    case .list: ForEach(contents.entries) { row($0) }
                    case .grid: grid(contents.entries)
                    }
                    if contents.more > 0 { note(L("+ %lld more", contents.more)) }
                }
            }
        } else if let failure = model.failure {
            note(L("%@ Allow access in System Settings › Privacy & Security › Files and Folders.", failure))
        } else {
            note("")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11 * scale)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ entry: FolderEntry) -> some View {
        HStack(spacing: 8) {
            FileIcon(url: entry.url, modified: entry.modified, size: 20 * scale)
            Text(entry.name)
                .font(.system(size: 13 * scale))
                .foregroundStyle(context.color(nil, fallback: .primary))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 6)
            if let detail = detail(of: entry) {
                Text(detail).font(.system(size: 11 * scale)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .modifier(EntryBehavior(entry: entry, context: context))
    }

    private func detail(of entry: FolderEntry) -> String? {
        switch spec.detail {
        case .none: return nil
        case .date:
            return entry.modified == .distantPast ? nil
                : entry.modified.formatted(.relative(presentation: .named, unitsStyle: .abbreviated))
        case .size: return entry.isFolder ? nil : ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)
        }
    }

    private func grid(_ entries: [FolderEntry]) -> some View {
        let columns = max(1, spec.columns)
        let rows = stride(from: 0, to: entries.count, by: columns).map { Array(entries[$0..<min($0 + columns, entries.count)]) }
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 4) {
                    ForEach(row) { cell($0) }
                }
            }
        }
    }

    private func cell(_ entry: FolderEntry) -> some View {
        VStack(spacing: 3) {
            FileIcon(url: entry.url, modified: entry.modified, size: 44 * scale)
            Text(entry.name)
                .font(.system(size: 10 * scale))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
        }
        .frame(width: 68 * scale)
        .contentShape(Rectangle())
        .modifier(EntryBehavior(entry: entry, context: context))
    }
}

/// Receives files dropped on the folder and copies them in (see ``FolderDrop``). Highlights while a file is over it.
private struct DropCopy: ViewModifier {
    let spec: FolderSpec
    @Binding var targeted: Bool
    let done: () -> Void

    func body(content: Content) -> some View {
        if spec.drop == .copy {
            content
                .padding(6)
                .overlay {
                    if targeted {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay { Text(L("Drop to copy here")).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.accentColor) }
                    }
                }
                .padding(-6)
                .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                    receive(providers)
                    return true
                }
        } else {
            content
        }
    }

    private func receive(_ providers: [NSItemProvider]) {
        let folder = spec.url
        let group = DispatchGroup()
        let lock = NSLock()
        var files: [URL] = []
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { lock.lock(); files.append(url); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .global(qos: .utility)) {
            FolderListing.copy(files, into: folder)
            DispatchQueue.main.async { done() }
        }
    }
}

/// Click to open, drag to take the file somewhere, right-click for the Finder.
private struct EntryBehavior: ViewModifier {
    let entry: FolderEntry
    let context: RenderContext

    func body(content: Content) -> some View {
        content
            .onTapGesture { context.perform?(ButtonInvocation(action: .openPath(entry.url.path))) }
            .onDrag { NSItemProvider(object: entry.url as NSURL) }
            .contextMenu {
                Button(L("Open")) { context.perform?(ButtonInvocation(action: .openPath(entry.url.path))) }
                Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }
                Button(L("Copy Path")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(entry.url.path, forType: .string)
                }
            }
            .help(entry.url.path)
            .accessibilityLabel(Text(entry.name))
            .accessibilityAddTraits(.isButton)
    }
}

/// The file's icon, replaced by a small preview when it is a picture.
private struct FileIcon: View {
    let url: URL
    let modified: Date
    let size: CGFloat
    @State private var preview: NSImage?

    var body: some View {
        Image(nsImage: preview ?? NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .aspectRatio(contentMode: preview == nil ? .fit : .fill)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: preview == nil ? 0 : size * 0.12, style: .continuous))
            .task(id: url) { preview = await Thumbnails.image(at: url, modified: modified, size: size * 2) }
            .accessibilityHidden(true)
    }
}

/// Small previews of pictures, remembered until the file changes.
@MainActor
private enum Thumbnails {
    private static var cache: [String: NSImage] = [:]
    private static let extensions: Set<String> = ["jpg", "jpeg", "png", "heic", "gif", "tiff", "tif", "bmp"]

    static func image(at url: URL, modified: Date, size: CGFloat) async -> NSImage? {
        guard extensions.contains(url.pathExtension.lowercased()) else { return nil }
        let key = "\(url.path)|\(modified.timeIntervalSince1970)|\(Int(size))"
        if let hit = cache[key] { return hit }
        let image = await Task.detached(priority: .utility) { () -> NSImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceThumbnailMaxPixelSize: size]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }.value
        if let image {
            if cache.count > 300 { cache.removeAll() }
            cache[key] = image
        }
        return image
    }
}
