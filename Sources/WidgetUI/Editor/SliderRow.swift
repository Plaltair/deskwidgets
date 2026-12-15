import SwiftUI

/// A slider for rough changes, with a field next to it to type the exact number (see ``NumberField``).
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    /// What the slider rounds to. A typed number is kept to one decimal.
    var step: Double = 0.5
    var unit: String?
    /// Digits after the point in the typed number.
    var fractionDigits = 1

    init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double = 0.5,
         unit: String? = nil, fractionDigits: Int = 1) {
        self.fractionDigits = fractionDigits
        self.title = title
        _value = value
        self.range = range
        self.step = step
        self.unit = unit
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                Slider(value: Binding(get: { clamped(value) },
                                      set: { value = ($0 / step).rounded() * step }), in: range)
                    .labelsHidden()
                    .accessibilityLabel(title)
                NumberField(title: title, value: $value, range: range, fractionDigits: fractionDigits)
                    .frame(width: 52)
                if let unit { Text(unit).foregroundStyle(.secondary) }
            }
        }
    }

    private func clamped(_ number: Double) -> Double {
        min(max(number, range.lowerBound), range.upperBound)
    }
}
