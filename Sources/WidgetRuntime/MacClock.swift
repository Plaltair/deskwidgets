import AppKit
import Foundation
import WidgetCore

/// Keeps the `mac.time` and `mac.time_seconds` variables of the widgets that use them up to date.
///
/// One timer serves every widget: it is armed only for the next minute (or second, while a widget shows
/// seconds), with some leeway so the system can fire it together with other timers, and it is off when no
/// loaded widget reads the time. There is no polling and no process.
@MainActor
public final class MacClock {
    public static let shared = MacClock()

    private struct Subscriber {
        weak var store: WidgetStateStore?
        var variables: Set<MacVariable>
    }

    private var subscribers: [ObjectIdentifier: Subscriber] = [:]
    private var timer: DispatchSourceTimer?
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    /// Whether a timer is armed (for tests).
    public var isRunning: Bool { timer != nil }

    init() {}

    /// Starts keeping `variables` of `store` current, now and from here on.
    public func subscribe(_ store: WidgetStateStore, to variables: Set<MacVariable>) {
        let variables = variables.intersection(MacVariable.timeVariables)
        guard !variables.isEmpty else { return unsubscribe(store) }
        subscribers[ObjectIdentifier(store)] = Subscriber(store: store, variables: variables)
        store.setMacTime(at: Date(), variables: variables)
        observeSystem()
        reschedule()
    }

    public func unsubscribe(_ store: WidgetStateStore) {
        subscribers[ObjectIdentifier(store)] = nil
        reschedule()
    }

    private func tick() {
        let now = Date()
        for (key, subscriber) in subscribers {
            guard let store = subscriber.store else { subscribers[key] = nil; continue }
            store.setMacTime(at: now, variables: subscriber.variables)
        }
        reschedule()
    }

    private func reschedule() {
        timer?.cancel()
        timer = nil
        subscribers = subscribers.filter { $0.value.store != nil }
        guard !subscribers.isEmpty else { return stopObserving() }
        // The nearest change that anyone shows: the next second, minute or hour.
        let wanted = subscribers.values.reduce(into: Set<MacVariable>()) { $0.formUnion($1.variables) }
        let now = Date()
        let (wait, leeway) = Self.nextChange(after: now, for: wanted)
        let source = DispatchSource.makeTimerSource(queue: .main)
        // A little late is fine; some leeway lets the system group the wake-up with others.
        source.schedule(deadline: .now() + wait, leeway: leeway)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tick() } }
        source.resume()
        timer = source
    }

    /// Seconds to wait until the nearest change of any of `variables`, and how late it may be.
    static func nextChange(after now: Date, for variables: Set<MacVariable>) -> (wait: TimeInterval, leeway: DispatchTimeInterval) {
        let t = now.timeIntervalSince1970
        func boundary(_ step: TimeInterval) -> TimeInterval { (t / step).rounded(.down) * step + step - t }
        if variables.contains(.timeSeconds) { return (max(0.001, boundary(1)), .milliseconds(30)) }
        if variables.contains(.time) { return (max(0.001, boundary(60)), .milliseconds(250)) }
        // Only the hour is read: wait for the next full hour of the Mac's time zone.
        let next = Calendar.current.nextDate(after: now, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .nextTime)
        return (max(1, next?.timeIntervalSince(now) ?? 3600), .seconds(1))
    }

    /// After sleep, or when the clock or the time zone is changed, the hands of time must be read again.
    private func observeSystem() {
        guard observers.isEmpty else { return }
        let names: [(NotificationCenter, Notification.Name)] = [
            (NotificationCenter.default, .NSSystemClockDidChange),
            (NotificationCenter.default, NSNotification.Name.NSSystemTimeZoneDidChange),
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
        ]
        observers = names.map { center, name in
            (center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            })
        }
    }

    private func stopObserving() {
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
    }
}
