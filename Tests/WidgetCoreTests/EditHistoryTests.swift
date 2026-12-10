import XCTest
import WidgetCore

final class EditHistoryTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 0)

    func testUndoAndRedoWalkBackAndForth() {
        var history = EditHistory<Int>()
        history.record(1)
        history.record(2)
        XCTAssertEqual(history.undo(from: 3), 2)
        XCTAssertEqual(history.undo(from: 2), 1)
        XCTAssertNil(history.undo(from: 1))
        XCTAssertEqual(history.redo(from: 1), 2)
        XCTAssertEqual(history.redo(from: 2), 3)
        XCTAssertNil(history.redo(from: 3))
    }

    func testANewChangeForgetsWhatWasUndone() {
        var history = EditHistory<Int>()
        history.record(1)
        _ = history.undo(from: 2)
        history.record(1)
        XCTAssertFalse(history.canRedo)
    }

    func testQuickChangesOfOneGroupAreOneStep() {
        var history = EditHistory<Int>()
        for value in 0..<5 {
            history.record(value, group: "slider", at: start.addingTimeInterval(Double(value) * 0.5))
        }
        XCTAssertEqual(history.undo(from: 5), 0)
        XCTAssertFalse(history.canUndo)
    }

    func testAPauseOrAnotherGroupStartsANewStep() {
        var history = EditHistory<Int>()
        history.record(0, group: "a", at: start)
        history.record(1, group: "a", at: start.addingTimeInterval(5))
        history.record(2, group: "b", at: start.addingTimeInterval(5.1))
        history.record(3, at: start.addingTimeInterval(5.2))
        history.record(4, at: start.addingTimeInterval(5.3))
        var current = 5
        var steps: [Int] = []
        while let previous = history.undo(from: current) {
            steps.append(previous)
            current = previous
        }
        XCTAssertEqual(steps, [4, 3, 2, 1, 0])
    }

    func testAChangeAfterUndoIsNotMergedWithTheOneBefore() {
        var history = EditHistory<Int>()
        history.record(0, group: "a", at: start)
        history.record(1, group: "b", at: start)
        _ = history.undo(from: 2)
        history.record(1, group: "b", at: start.addingTimeInterval(0.1))
        XCTAssertEqual(history.undo(from: 7), 1)
    }

    func testOnlyTheLatestStepsAreKept() {
        var history = EditHistory<Int>(limit: 2)
        for value in 0..<4 { history.record(value) }
        XCTAssertEqual(history.undo(from: 4), 3)
        XCTAssertEqual(history.undo(from: 3), 2)
        XCTAssertNil(history.undo(from: 2))
    }
}
