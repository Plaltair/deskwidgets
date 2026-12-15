import SwiftUI
import WidgetCore

/// A plain shape: filled, outlined, or the primary color when neither is asked for.
struct ShapeNodeView: View {
    let spec: ShapeSpec
    let context: RenderContext

    var body: some View {
        switch spec.shape {
        case .rect: drawn(RoundedRectangle(cornerRadius: spec.radius, style: .continuous))
        case .circle: drawn(Circle())
        case .capsule: drawn(Capsule())
        }
    }

    @ViewBuilder private func drawn<S: InsettableShape>(_ shape: S) -> some View {
        let outlineOnly = spec.fill == nil && spec.stroke != nil
        shape
            .fill(outlineOnly ? Color.clear : context.color(spec.fill, fallback: .primary))
            .overlay {
                if let stroke = spec.stroke {
                    shape.strokeBorder(context.color(stroke, fallback: .primary), lineWidth: spec.lineWidth)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Turns what it wraps. An `angle` follows the data; a `clock` follows the time of the Mac and is moved
/// by the system's timeline once a minute (once a second for the second hand): no script, no polling.
struct RotationModifier: ViewModifier {
    let spec: RotationSpec?
    let context: RenderContext

    @ViewBuilder func body(content: Content) -> some View {
        if let spec, let hand = spec.clock {
            ClockRotation(content: content, hand: hand,
                          zone: spec.timezone.flatMap(TimeZone.init(identifier:)) ?? .current)
        } else if let spec {
            let degrees = Double(context.resolve(spec.angle ?? "").trimmingCharacters(in: .whitespaces)) ?? 0
            content.rotationEffect(.degrees(degrees))
        } else {
            content
        }
    }
}

private struct ClockRotation<Content: View>: View {
    let content: Content
    let hand: ClockHand
    let zone: TimeZone

    /// Whole seconds count from the reference date, so the entries fall on the second.
    private static var secondsAnchor: Date { Date(timeIntervalSinceReferenceDate: 0) }

    var body: some View {
        if hand == .second {
            TimelineView(.periodic(from: Self.secondsAnchor, by: 1)) { turned($0.date) }
        } else {
            TimelineView(.everyMinute) { turned($0.date) }
        }
    }

    private func turned(_ date: Date) -> some View {
        content.rotationEffect(.degrees(RotationSpec.clockAngle(hand, at: date, in: zone)))
    }
}
