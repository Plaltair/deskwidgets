import SwiftUI

/// What typing a number means, apart from the field that shows it.
enum NumberInput {
    /// A number as typed: spaces around it are ignored, a comma is a decimal point. `nil` when it is not one.
    static func parse(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    static func rounded(_ number: Double, digits: Int) -> Double {
        let factor = pow(10, Double(digits))
        return (number * factor).rounded() / factor
    }

    /// What to apply while the user is still typing: a number that is already inside the range, else nothing
    /// (the "1" on the way to "150" must not become 10).
    static func live(_ text: String, range: ClosedRange<Double>, digits: Int) -> Double? {
        guard let number = parse(text), range.contains(number) else { return nil }
        return rounded(number, digits: digits)
    }

    /// What the field holds when the user is done: the number brought into the range, or `current` when
    /// nothing usable was typed.
    static func committed(_ text: String, current: Double, range: ClosedRange<Double>, digits: Int) -> Double {
        guard let number = parse(text) else { return current }
        return rounded(min(max(number, range.lowerBound), range.upperBound), digits: digits)
    }
}

/// A field to type a number in. The text is the user's while the field has the focus: it is never
/// rewritten from the value (clamped, rounded or changed by the model) until the user is done. Typing 150
/// into a field that cannot go under 10 must not turn the first digit into 10 before the next one arrives.
///
/// A number inside `range` is applied as it is typed, so the preview follows; one outside waits for Return
/// or for the focus to leave, and is then brought into the range.
struct NumberField: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    /// Digits after the point that are kept and shown (at most).
    var fractionDigits = 1

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(title, text: $text)
            .focused($focused)
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .onAppear { text = format(value) }
            // The value moved by itself (the slider, undo, another element): show it, unless typing.
            .onChange(of: value) { _, new in if !focused { text = format(new) } }
            .onChange(of: text) { _, new in
                guard focused, let number = NumberInput.live(new, range: range, digits: fractionDigits),
                      number != value else { return }
                value = number
            }
            .onChange(of: focused) { _, hasFocus in if !hasFocus { commit() } }
            .onSubmit { commit() }
    }

    /// Takes what is typed, inside the range. Nothing typed, or not a number, changes nothing.
    private func commit() {
        let new = NumberInput.committed(text, current: value, range: range, digits: fractionDigits)
        if new != value { value = new }
        text = format(value)
    }

    private func format(_ number: Double) -> String {
        number.formatted(.number.precision(.fractionLength(0...fractionDigits)).grouping(.never))
    }
}
