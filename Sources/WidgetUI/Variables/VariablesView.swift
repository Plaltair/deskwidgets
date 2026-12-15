import AppKit
import SwiftUI
import WidgetCore
import WidgetRuntime

/// Every value DeskWidgets keeps for widgets (`mac.time`, …), with what each is for, how much it costs,
/// ready-made templates that use it, and a button to copy each one.
struct VariablesView: View {
    /// The variables whose card is closed. Everything starts closed: the cards still show what each costs and a Copy button.
    @State private var collapsed = Set(MacVariable.allCases)

    var body: some View {
        // The examples show what they give right now, so the view is redrawn each second while it is open.
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let system = MacSystem.values(for: Set(MacVariable.allCases))
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    ForEach(MacVariable.allCases) { variable in
                        VariableCard(variable: variable, date: timeline.date, system: system, isOpen: isOpen(variable))
                    }
                    Text(L("Paste a template into a Text element in the editor, or into the value of a text in the widget's file. It works in colors, visible and rotate too."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 560, idealWidth: 620, minHeight: 480, idealHeight: 640)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func isOpen(_ variable: MacVariable) -> Binding<Bool> {
        Binding(get: { !collapsed.contains(variable) },
                set: { if $0 { collapsed.remove(variable) } else { collapsed.insert(variable) } })
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "curlybraces")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.65)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(L("Variables from DeskWidgets")).font(.title2.weight(.semibold))
                Text(L("Values the app keeps up to date for you. Put one in a widget and it follows by itself: no script needed."))
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(collapsed.isEmpty ? L("Collapse all") : L("Expand all")) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    collapsed = collapsed.isEmpty ? Set(MacVariable.allCases) : []
                }
            }
            .buttonStyle(.link)
            .controlSize(.small)
        }
    }
}

private struct VariableCard: View {
    let variable: MacVariable
    let date: Date
    let system: [String: TemplateValue]
    @Binding var isOpen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Button(action: toggle) {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .frame(width: 12)
                        Image(systemName: variable.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 32, height: 32)
                            .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 10) {
                                Text(variable.title).font(.headline)
                                if variable.isCheap {
                                    chip(L("Almost free"), symbol: "leaf.fill", color: .green)
                                } else {
                                    chip(L("Redraws the widget every second"), symbol: "bolt.fill", color: .orange)
                                }
                            }
                            HStack(spacing: 10) {
                                Text(variable.path)
                                    .font(.system(.caption, design: .monospaced).weight(.medium))
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                                chip(variable.changes, symbol: "arrow.triangle.2.circlepath", color: .secondary)
                            }
                        }
                        Spacer(minLength: 8)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isOpen ? L("Collapse %@", variable.title) : L("Expand %@", variable.title))
                CopyButton(text: variable.template, label: L("Copy"))
            }
            if isOpen {
                Text(variable.summary).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(Array(variable.examples.enumerated()), id: \.element.id) { index, example in
                        if index > 0 { Divider() }
                        ExampleRow(example: example, date: date, system: system)
                    }
                }
                .background(Color(nsColor: .textBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.quaternary))
                .transition(.opacity)
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.quaternary))
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { isOpen.toggle() }
    }

    private func chip(_ text: String, symbol: String, color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(color)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .fixedSize()
    }
}

private struct ExampleRow: View {
    let example: MacVariableExample
    let date: Date
    let system: [String: TemplateValue]

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(example.title).font(.caption).foregroundStyle(.secondary)
                Text(MacVariable.preview(example.template, at: date, system: system))
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                Text(example.template)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            CopyButton(text: example.template, label: L("Copy"))
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }
}

/// Copies `text` to the clipboard and says so for a moment.
struct CopyButton: View {
    let text: String
    let label: String
    @State private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                copied = false
            }
        } label: {
            Label(copied ? L("Copied") : label, systemImage: copied ? "checkmark" : "doc.on.doc")
                .labelStyle(.titleAndIcon)
                .frame(minWidth: 68)
        }
        .controlSize(.small)
        .buttonStyle(.bordered)
        .tint(copied ? .green : nil)
        .help(L("Copy %@", text))
        .accessibilityLabel(L("Copy %@", text))
    }
}
