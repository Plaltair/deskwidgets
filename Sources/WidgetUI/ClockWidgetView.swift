import SwiftUI

/// Hardcoded clock widget used by the milestone 1 prototype.
public struct ClockWidgetView: View {
    public init() {}

    public var body: some View {
        // TimelineView only redraws when the date changes (once per second).
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(spacing: 2) {
                Text(context.date, format: .dateTime.hour().minute().second())
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text("Clock"))
        }
        .fixedSize()
    }
}
