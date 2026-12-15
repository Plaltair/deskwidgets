import WidgetCore
import XCTest
@testable import WidgetRuntime

@MainActor
final class MacClockTests: XCTestCase {
    private func seconds(_ store: WidgetStateStore) -> Double? {
        store.evaluate("{{ mac.time_seconds }}").asNumber
    }

    func testAStoreStartsWithTheCurrentTimeSoAPreviewIsNotEmpty() {
        let store = WidgetStateStore()
        let now = Date().timeIntervalSince1970
        XCTAssertEqual(try XCTUnwrap(seconds(store)), now, accuracy: 2)
        let minute = store.evaluate("{{ mac.time }}").asNumber
        XCTAssertEqual(try XCTUnwrap(minute).truncatingRemainder(dividingBy: 60), 0)
    }

    func testTemplatesReadTheTimeFromMac() {
        let store = WidgetStateStore(data: .object(["n": .number(3)]))
        store.setMacTime(at: Date(timeIntervalSince1970: 1_800_000_000), variables: [.time, .timeSeconds])
        XCTAssertEqual(store.resolve("{{ mac.time_seconds | date('HH:mm:ss', 'UTC') }}"), "08:00:00")
        XCTAssertEqual(store.resolve("{{ mac.time | date('HH:mm', 'Asia/Tokyo') }}"), "17:00")
        XCTAssertEqual(store.resolve("{{ n }}"), "3", "the data of the script is still there")
    }

    func testTheMinuteVariableChangesOnTheMinuteAndPublishesNothingInBetween() {
        let store = WidgetStateStore()
        var published = 0
        let subscription = store.$mac.dropFirst().sink { _ in published += 1 }
        defer { subscription.cancel() }
        store.setMacTime(at: Date(timeIntervalSince1970: 1_800_000_010), variables: [.time])
        let first = published
        store.setMacTime(at: Date(timeIntervalSince1970: 1_800_000_020), variables: [.time])
        XCTAssertEqual(published, first, "same minute: nothing to redraw")
        store.setMacTime(at: Date(timeIntervalSince1970: 1_800_000_070), variables: [.time])
        XCTAssertEqual(published, first + 1)
    }

    func testTheHourVariableIsTheHourOfTheDay() {
        let store = WidgetStateStore()
        let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 13, minute: 30))!
        store.setMacTime(at: noon, variables: [.hour])
        XCTAssertEqual(store.resolve("{{ mac.hour }}"), "13")
        XCTAssertEqual(store.resolve("{{ mac.hour < 18 ? 'afternoon' : 'evening' }}"), "afternoon")
    }

    func testTheClockWaitsOnlyForTheChangeThatIsShown() {
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 13, minute: 30, second: 20))!
        XCTAssertEqual(MacClock.nextChange(after: now, for: [.timeSeconds, .time, .hour]).wait, 1, accuracy: 0.01)
        XCTAssertEqual(MacClock.nextChange(after: now, for: [.time, .hour]).wait, 40, accuracy: 0.01)
        XCTAssertEqual(MacClock.nextChange(after: now, for: [.hour]).wait, 29 * 60 + 40, accuracy: 0.01, "an hour reader sleeps until 14:00")
    }

    func testTheClockRunsOnlyWhileSomeoneReadsTheTime() {
        let clock = MacClock()
        let store = WidgetStateStore()
        XCTAssertFalse(clock.isRunning)
        clock.subscribe(store, to: [.time])
        XCTAssertTrue(clock.isRunning)
        clock.unsubscribe(store)
        XCTAssertFalse(clock.isRunning, "no widget reads the time: no timer")
    }

    func testTheSecondsVariableAdvancesOnItsOwn() async throws {
        let clock = MacClock()
        let store = WidgetStateStore()
        store.setMacTime(at: Date(timeIntervalSince1970: 0), variables: [.timeSeconds])
        clock.subscribe(store, to: [.timeSeconds])
        defer { clock.unsubscribe(store) }
        let start = try XCTUnwrap(seconds(store))
        let moved = await waitUntil(timeout: 3) { (self.seconds(store) ?? 0) > start }
        XCTAssertTrue(moved)
        XCTAssertEqual(try XCTUnwrap(seconds(store)), Date().timeIntervalSince1970, accuracy: 2)
    }

    func testAWidgetWithoutAScriptStillGetsItsTimeAndLetsGoOfItOnStop() throws {
        let folder = try TempFolder()
        let layout = LayoutNode(.text(TextSpec(value: "{{ mac.time_seconds | date('HH:mm:ss') }}")))
        let controller = WidgetController(definition: WidgetDefinition(name: "t", layout: layout),
                                          widgetFile: folder.url.appendingPathComponent("t.yaml"), configDirectory: folder.url)
        XCTAssertEqual(layout.macVariables, [.timeSeconds])
        controller.start()
        XCTAssertTrue(MacClock.shared.isRunning)
        controller.stop()
        XCTAssertFalse(MacClock.shared.isRunning)
    }

    func testAWidgetThatDoesNotReadTheTimeStartsNoTimer() throws {
        let folder = try TempFolder()
        let controller = WidgetController(definition: WidgetDefinition(name: "t", layout: LayoutNode(.spacer(minLength: nil))),
                                          widgetFile: folder.url.appendingPathComponent("t.yaml"), configDirectory: folder.url)
        controller.start()
        defer { controller.stop() }
        XCTAssertFalse(MacClock.shared.isRunning)
    }
}
