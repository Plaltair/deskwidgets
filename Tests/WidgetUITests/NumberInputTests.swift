import XCTest
@testable import WidgetUI

final class NumberInputTests: XCTestCase {
    private let range = 10.0...600.0

    func testTypingDoesNotChangeTheDigitsThatAreComing() {
        // On the way to 150 the first digit is below the minimum: nothing is applied, nothing is rewritten.
        XCTAssertNil(NumberInput.live("1", range: range, digits: 0))
        XCTAssertEqual(NumberInput.live("15", range: range, digits: 0), 15)
        XCTAssertEqual(NumberInput.live("150", range: range, digits: 0), 150)
        XCTAssertNil(NumberInput.live("1500", range: range, digits: 0), "too big waits for the end")
        XCTAssertNil(NumberInput.live("", range: range, digits: 0))
        XCTAssertNil(NumberInput.live("-", range: range, digits: 0))
    }

    func testTheEndBringsTheNumberIntoTheRange() {
        XCTAssertEqual(NumberInput.committed("5", current: 100, range: range, digits: 0), 10)
        XCTAssertEqual(NumberInput.committed("700", current: 100, range: range, digits: 0), 600)
        XCTAssertEqual(NumberInput.committed("250", current: 100, range: range, digits: 0), 250)
    }

    func testNothingUsableLeavesTheValueAlone() {
        XCTAssertEqual(NumberInput.committed("", current: 100, range: range, digits: 0), 100)
        XCTAssertEqual(NumberInput.committed("abc", current: 100, range: range, digits: 0), 100)
    }

    func testDecimalsAndCommas() {
        XCTAssertEqual(NumberInput.parse(" 12,5 "), 12.5)
        XCTAssertEqual(NumberInput.committed("12,56", current: 1, range: range, digits: 1), 12.6)
        XCTAssertEqual(NumberInput.live("12.56", range: range, digits: 0), 13)
    }
}
