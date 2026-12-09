import AppKit
import SwiftUI
import WidgetCore
import WidgetRuntime

/// Renders a widget's layout tree, re-rendering when its data changes.
public struct WidgetView: View {
    private let definition: WidgetDefinition
    @ObservedObject private var store: WidgetStateStore

    /// - Parameters:
    ///   - definition: The parsed widget.
    ///   - store: Holds the script data that `{{ }}` templates read.
    @MainActor
    public init(definition: WidgetDefinition, store: WidgetStateStore) {
        self.definition = definition
        self.store = store
    }

    /// Renders without live data: templates see an empty object.
    @MainActor
    public init(definition: WidgetDefinition) {
        self.init(definition: definition, store: WidgetStateStore())
    }

    public var body: some View {
        LayoutView(node: definition.layout, resolve: { store.resolve($0) })
            .fixedSize()
    }
}

struct LayoutView: View {
    let node: LayoutNode
    let resolve: (String) -> String

    var body: some View {
        content.modifier(StyleModifier(style: node.style, resolve: resolve))
    }

    @ViewBuilder private var content: some View {
        switch node.kind {
        case .vstack(let spec):
            VStack(alignment: spec.alignment.horizontal, spacing: spec.spacing.map { CGFloat($0) }) { children(spec) }
        case .hstack(let spec):
            HStack(alignment: spec.alignment.vertical, spacing: spec.spacing.map { CGFloat($0) }) { children(spec) }
        case .text(let spec):
            Text(resolve(spec.value))
                .font(spec.font.swiftUI)
                .foregroundStyle(spec.color?.resolved(using: resolve)?.swiftUI ?? Color.primary)
                .lineLimit(spec.lineLimit)
        case .icon(let spec):
            Image(systemName: resolve(spec.name))
                .font(.system(size: spec.size, weight: spec.weight.swiftUI))
                .foregroundStyle(spec.color?.resolved(using: resolve)?.swiftUI ?? Color.primary)
                .accessibilityHidden(true)
        case .bar(let spec):
            BarView(spec: spec, resolve: resolve)
        case .spacer(let minLength):
            Spacer(minLength: minLength.map { CGFloat($0) })
        }
    }

    private func children(_ spec: StackSpec) -> some View {
        ForEach(Array(spec.children.enumerated()), id: \.offset) { _, child in
            LayoutView(node: child, resolve: resolve)
        }
    }
}

struct BarView: View {
    let spec: BarSpec
    let resolve: (String) -> String

    private var fraction: Double {
        let value = Double(resolve(spec.value).trimmingCharacters(in: .whitespaces)) ?? 0
        return min(max(value / spec.max, 0), 1)
    }

    var body: some View {
        let tint = spec.color?.resolved(using: resolve)?.swiftUI ?? Color.accentColor
        Capsule()
            .fill(Color.primary.opacity(0.15))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule().fill(tint).frame(width: proxy.size.width * fraction)
                }
            }
            .frame(minWidth: 60, minHeight: spec.height, maxHeight: spec.height)
            .accessibilityElement()
            .accessibilityValue(Text("\(Int((fraction * 100).rounded())) percent"))
    }
}

struct StyleModifier: ViewModifier {
    let style: Style
    let resolve: (String) -> String

    func body(content: Content) -> some View {
        content
            .padding(EdgeInsets(top: style.padding.top, leading: style.padding.leading,
                                bottom: style.padding.bottom, trailing: style.padding.trailing))
            .frame(width: style.width.map { CGFloat($0) }, height: style.height.map { CGFloat($0) })
            .background { backgroundView }
            .opacity(style.opacity)
    }

    @ViewBuilder private var backgroundView: some View {
        if let bg = style.background {
            ZStack {
                if let material = bg.material { VisualEffectView(material: material.appKit) }
                if let color = bg.color?.resolved(using: resolve) { color.swiftUI }
            }
            .clipShape(RoundedRectangle(cornerRadius: bg.radius, style: .continuous))
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = material
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) { view.material = material }
}
