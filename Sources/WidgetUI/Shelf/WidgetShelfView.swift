import AppKit
import SwiftUI
import WidgetRuntime

struct WidgetShelfView: View {
    @ObservedObject var model: ShelfModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                sidebar.frame(width: 210)
                Divider()
                grid
            }
            Divider()
            footer
        }
        .background(.regularMaterial)
        .overlay { if model.isDropTarget { dropHint } }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.15)))
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(L("Search widgets"), text: $model.search)
                .textFieldStyle(.roundedBorder)
                .padding(.bottom, 8)
            ForEach(ShelfModel.Filter.allCases, id: \.self) { filter in
                // The ready-made ones are not the user's widgets yet.
                if filter == .ready { Divider().padding(.vertical, 4) }
                Button {
                    model.filter = filter
                } label: {
                    HStack {
                        Text(filter.title)
                            .fontWeight(filter.isPartOfMine ? .regular : .semibold)
                            .padding(.leading, filter.isPartOfMine ? 14 : 0)
                        Spacer()
                        Text(verbatim: "\(model.count(filter))").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(model.filter == filter ? Color.white.opacity(0.14) : .clear,
                                in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.filter == filter ? .isSelected : [])
            }
            Spacer()
        }
        .padding(12)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 18)], spacing: 18) {
                if model.search.isEmpty, model.filter == .all || model.filter == .unused { NewWidgetCard(action: model.onNew) }
                ForEach(model.shown) { item in
                    ShelfCard(item: item, model: model)
                }
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack {
            Text(L("Drag a widget to the desktop · Drag it back here to remove it"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            Button(action: model.onDone) {
                Text(L("Done"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 5)
                    .background(Color.accentColor, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(L("Finish (Esc)"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        // The shelf can be dragged by here, out of the way of a widget behind it.
        .background(WindowDragArea())
    }

    private var dropHint: some View {
        ZStack {
            Color.black.opacity(0.65)
            Label(L("Release to remove from the desktop"), systemImage: "minus.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
        }
        .allowsHitTesting(false)
    }
}

/// A widget in the shelf. Clicking it puts it on the desktop or takes it off; dragging places it.
private struct ShelfCard: View {
    static let previewHeight: CGFloat = 128

    let item: ShelfItem
    let model: ShelfModel
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 6) {
            ShelfPreview(item: item, store: item.store)
                .frame(height: Self.previewHeight)
                .frame(maxWidth: .infinity)
                .background(Color.black.opacity(isHovered ? 0.4 : 0.25), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(item.isOnDesktop ? Color.accentColor : .white.opacity(0.1),
                                  lineWidth: item.isOnDesktop ? 2 : 1))
                .overlay(alignment: .topTrailing) { badge.padding(5) }
            HStack(spacing: 4) {
                if item.template?.dataSource?.usesNetwork == true {
                    Image(systemName: "globe").foregroundStyle(.secondary)
                }
                if item.hasProblem {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                }
                Text(item.title).lineLimit(1)
            }
            .font(.system(size: 12))
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { model.onToggle(item) }
        .gesture(DragGesture(minimumDistance: 6).onChanged { _ in model.onDrag(item) })
        .contextMenu {
            Button(item.isOnDesktop ? L("Remove from Desktop") : L("Add to Desktop")) { model.onToggle(item) }
            if item.template == nil {
                Button(L("Edit…")) { model.onEdit(item.name) }
                Button(L("Export…")) { model.onExport(item.name) }
            }
            if item.template == nil {
                Divider()
                Button(L("Move to Trash…"), role: .destructive) { model.onDelete(item.name) }
            }
        }
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.isOnDesktop ? L("%@, on the desktop", item.title) : item.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.onToggle(item) }
    }

    /// What a click does; for a ready-made widget also what it is, and what to know before adding it.
    private var help: String {
        guard let template = item.template else {
            return item.isOnDesktop ? L("Click to remove it from the desktop") : L("Click or drag to add it to the desktop")
        }
        return [template.summary, template.dataSource?.notice, L("Click or drag to add it to the desktop")]
            .compactMap { $0 }.joined(separator: "\n")
    }

    /// A check mark on those on the desktop; under the pointer, what a click would do.
    @ViewBuilder private var badge: some View {
        if isHovered {
            symbol(item.isOnDesktop ? "minus.circle.fill" : "plus.circle.fill", item.isOnDesktop ? .red : .green)
        } else if item.isOnDesktop {
            symbol("checkmark.circle.fill", .accentColor)
        }
    }

    private func symbol(_ name: String, _ color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 18))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, color)
    }
}

/// The widget, shrunk to fit its card.
private struct ShelfPreview: View {
    let item: ShelfItem
    @ObservedObject var store: WidgetStateStore
    @State private var size = CGSize.zero
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if item.lacksData {
            VStack(spacing: 6) {
                Image(systemName: "square.dashed").font(.system(size: 24))
                Text(L("Add it to see it")).font(.system(size: 10))
            }
            .foregroundStyle(.secondary)
        } else {
            GeometryReader { proxy in
                WidgetView(definition: item.definition, store: store, theme: item.theme, widgetFile: item.file)
                    .environment(\.materialBlendsWithinWindow, true)
                    .environment(\.colorScheme, item.theme.mode == .light ? .light : item.theme.mode == .dark ? .dark : colorScheme)
                    .background(GeometryReader { widget in
                        Color.clear
                            .onAppear { size = widget.size }
                            .onChange(of: widget.size) { _, new in size = new }
                    })
                    .scaleEffect(scale(in: proxy.size))
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .clipped()
            .allowsHitTesting(false)
        }
    }

    private func scale(in room: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        return min(1, max(0, room.width - 12) / size.width, max(0, room.height - 12) / size.height)
    }
}

private struct NewWidgetCard: View {
    private static let previewHeight = ShelfCard.previewHeight
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 28, weight: .light))
                    .frame(height: Self.previewHeight)
                    .frame(maxWidth: .infinity)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                Text(L("New Widget…")).font(.system(size: 12))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Moves the window when dragged.
private struct WindowDragArea: NSViewRepresentable {
    final class View: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) {}
}
