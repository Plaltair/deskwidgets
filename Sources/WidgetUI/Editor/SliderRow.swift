import SwiftUI

/// A slider for rough changes, with a field next to it to type the exact number.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    /// What the slider rounds to. A typed number is kept to one decimal.
    var step: Double = 0.5
    var unit: String?

    init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double = 0.5,
         unit: String? = nil) {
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
                TextField(title, value: typed, format: .number.precision(.fractionLength(0...1)))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 52)
                if let unit { Text(unit).foregroundStyle(.secondary) }
            }
        }
    }

    private var typed: Binding<Double> {
        Binding(get: { value }, set: { new in
            // Leaving the field without typing anything must not count as a change.
            let rounded = (clamped(new) * 10).rounded() / 10
            if abs(new - value) > 0.05 { value = rounded }
        })
    }

    private func clamped(_ number: Double) -> Double {
        min(max(number, range.lowerBound), range.upperBound)
    }
}
