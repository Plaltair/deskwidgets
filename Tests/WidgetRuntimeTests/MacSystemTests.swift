@testable import WidgetCore
@testable import WidgetRuntime
import XCTest

/// The `mac` variables that the Mac announces by itself: battery, appearance, Low Power Mode, sound.
@MainActor
final class MacSystemTests: XCTestCase {
    private func object(_ value: TemplateValue?) -> [String: TemplateValue] {
        guard case .object(let o)? = value else { XCTFail("not an object: \(String(describing: value))"); return [:] }
        return o
    }

    func testEveryVariableHasValuesWithTheFieldsItPromises() {
        let values = MacSystem.values(for: Set(MacVariable.allCases))
        XCTAssertNil(values["time"], "the time is the clock's, not this one's")
        XCTAssertEqual(values.count, MacVariable.allCases.filter { !$0.isTime }.count)
        let battery = object(values["battery"])
        XCTAssertNotNil(battery["present"])
        if battery["present"] == .bool(true) {
            for field in MacVariable.battery.fields { XCTAssertNotNil(battery[field], field) }
        }
        XCTAssertEqual(Set(object(values["sound"]).keys), Set(MacVariable.sound.fields))
        XCTAssertTrue([TemplateValue.string("light"), .string("dark")].contains(values["appearance"]!))
        XCTAssertEqual(Set(object(values["network"]).keys), Set(MacVariable.network.fields))
        XCTAssertTrue([TemplateValue.string("nominal"), .string("fair"), .string("serious"), .string("critical")].contains(values["thermal"]!))
        if case .bool? = values["low_power"] {} else { XCTFail("low_power is true or false") }
    }

    func testLevelsAreWholeNumbersBetweenZeroAndAHundred() {
        XCTAssertEqual(MacSystem.batteryValue(level: 57.4, charging: true, pluggedIn: true),
                       .object(["present": .bool(true), "level": .number(57), "charging": .bool(true), "plugged_in": .bool(true)]))
        XCTAssertEqual(object(MacSystem.batteryValue(level: 130, charging: false, pluggedIn: false))["level"], .number(100))
        XCTAssertEqual(object(MacSystem.soundValue(volume: -3, muted: true))["volume"], .number(0))
        XCTAssertEqual(object(MacSystem.soundValue(volume: 42.6, muted: false))["volume"], .number(43))
    }

    func testTheNetworkIsOnlineWithAKindOrNoneAtAll() {
        XCTAssertEqual(MacSystem.thermalName(.serious), "serious")
        let store = WidgetStateStore()
        store.setMac(["network": .object(["online": .bool(false), "kind": .string("none")]), "thermal": .string("fair")])
        XCTAssertEqual(store.resolve("{{ mac.network.online ? 'Online' : 'Offline' }}"), "Offline")
        XCTAssertEqual(store.resolve("{{ mac.network.kind }}"), "none")
        XCTAssertEqual(store.resolve("{{ mac.thermal == 'nominal' ? 'ok' : 'warm' }}"), "warm")
    }

    func testTheNetworkAndTheThermalStateListenOnlyWhileRead() {
        let system = MacSystem()
        let store = WidgetStateStore()
        system.subscribe(store, to: [.network, .thermal])
        XCTAssertEqual(system.listening, [.network, .thermal])
        system.unsubscribe(store)
        XCTAssertTrue(system.listening.isEmpty)
    }

    func testAWidgetReadsThemThroughItsStore() {
        let system = MacSystem()
        let store = WidgetStateStore()
        system.subscribe(store, to: [.appearance, .battery, .time])
        XCTAssertTrue(["light", "dark"].contains(store.resolve("{{ mac.appearance }}")))
        XCTAssertFalse(store.resolve("{{ mac.battery.present }}").isEmpty)
        XCTAssertEqual(system.listening, [.appearance, .battery], "the time is not its business")
        system.unsubscribe(store)
        XCTAssertTrue(system.listening.isEmpty, "nobody reads anything: nothing is listened to")
    }

    func testAListenerLivesOnlyWhileSomeoneReadsThatVariable() {
        let system = MacSystem()
        let a = WidgetStateStore(), b = WidgetStateStore()
        system.subscribe(a, to: [.sound])
        system.subscribe(b, to: [.sound, .lowPower])
        XCTAssertEqual(system.listening, [.sound, .lowPower])
        system.unsubscribe(b)
        XCTAssertEqual(system.listening, [.sound])
        system.unsubscribe(a)
        XCTAssertTrue(system.listening.isEmpty)
    }

    func testTimeOnlyWidgetsDoNotStartAnything() {
        let system = MacSystem()
        let store = WidgetStateStore()
        system.subscribe(store, to: [.time, .hour])
        XCTAssertTrue(system.listening.isEmpty)
    }

    func testTheValuesCanBeUsedInTemplates() {
        let store = WidgetStateStore()
        store.setMac(["battery": MacSystem.batteryValue(level: 18, charging: false, pluggedIn: false),
                      "sound": MacSystem.soundValue(volume: 40, muted: true),
                      "low_power": .bool(true), "appearance": .string("dark")])
        XCTAssertEqual(store.resolve("{{ mac.battery.level < 20 ? '#FF453A' : 'white' }}"), "#FF453A")
        XCTAssertEqual(store.resolve("{{ mac.battery.charging ? 'Charging' : 'On battery' }}"), "On battery")
        XCTAssertEqual(store.resolve("{{ mac.sound.muted ? 'Muted' : 'On' }}"), "Muted")
        XCTAssertEqual(store.resolve("{{ mac.low_power ? 'Low Power Mode' : '' }}"), "Low Power Mode")
        XCTAssertEqual(store.resolve("{{ mac.appearance == 'dark' ? 'white' : 'black' }}"), "white")
    }

    func testTheExamplesInTheVariablesWindowGiveSomething() {
        let system = MacSystem.values(for: Set(MacVariable.allCases))
        // A Mac with no battery (a desktop, a CI runner) has no level to show.
        let store = WidgetStateStore()
        store.setMac(system)
        let hasBattery = store.resolve("{{ mac.battery.present }}") == "true"
        for variable in MacVariable.allCases where !variable.isTime && variable != .lowPower
            && (variable != .battery || hasBattery) {
            for example in variable.examples {
                XCTAssertFalse(MacVariable.preview(example.template, at: Date(), system: system).isEmpty, example.template)
            }
        }
    }

    func testAStartedWidgetListensAndLetsGoWhenStopped() throws {
        let folder = try TempFolder()
        let layout = LayoutNode(.text(TextSpec(value: "{{ mac.battery.level }} {{ mac.sound.volume }} {{ mac.appearance }}")))
        let controller = WidgetController(definition: WidgetDefinition(name: "t", layout: layout),
                                          widgetFile: folder.url.appendingPathComponent("t.yaml"), configDirectory: folder.url)
        XCTAssertEqual(layout.macVariables, [.battery, .sound, .appearance])
        controller.start()
        XCTAssertEqual(MacSystem.shared.listening, [.battery, .sound, .appearance])
        XCTAssertFalse(controller.store.resolve("{{ mac.sound.volume }}").isEmpty, "the first reading is there at once")
        controller.stop()
        XCTAssertTrue(MacSystem.shared.listening.isEmpty)
    }
}
