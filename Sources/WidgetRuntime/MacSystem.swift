import AppKit
import AudioToolbox
import CoreAudio
import Foundation
import IOKit.ps
import WidgetCore

/// Keeps the `mac` variables that are not about time (battery, appearance, Low Power Mode, sound) up to date.
///
/// Nothing is polled. Each one is read once when a widget starts to use it, and again when the Mac says it
/// changed, through the same public notifications the `source.on` events use. A listener exists only while
/// a loaded widget reads that variable, and no process is started.
@MainActor
public final class MacSystem {
    public static let shared = MacSystem()

    private struct Subscriber {
        weak var store: WidgetStateStore?
        var variables: Set<MacVariable>
    }

    private var subscribers: [ObjectIdentifier: Subscriber] = [:]
    private var listeners: [MacVariable: Listener] = [:]

    /// The variables somebody reads right now, which have a listener (for tests).
    public var listening: Set<MacVariable> { Set(listeners.keys) }

    init() {}

    public func subscribe(_ store: WidgetStateStore, to variables: Set<MacVariable>) {
        let variables = variables.subtracting(MacVariable.timeVariables)
        guard !variables.isEmpty else { return unsubscribe(store) }
        subscribers[ObjectIdentifier(store)] = Subscriber(store: store, variables: variables)
        store.setMac(Self.values(for: variables))
        update()
    }

    public func unsubscribe(_ store: WidgetStateStore) {
        subscribers[ObjectIdentifier(store)] = nil
        update()
    }

    /// Starts the listeners that are needed and stops the ones that are not.
    private func update() {
        subscribers = subscribers.filter { $0.value.store != nil }
        let wanted = subscribers.values.reduce(into: Set<MacVariable>()) { $0.formUnion($1.variables) }
        for variable in listeners.keys where !wanted.contains(variable) { listeners[variable] = nil }
        for variable in wanted where listeners[variable] == nil {
            listeners[variable] = Listener(variable) { [weak self] in self?.changed(variable) }
        }
    }

    private func changed(_ variable: MacVariable) {
        let value = Self.values(for: [variable])
        for subscriber in subscribers.values where subscriber.variables.contains(variable) {
            subscriber.store?.setMac(value)
        }
    }

    // MARK: Reading

    /// The current value of each of `variables` (the time ones are left out), by the name after `mac.`.
    public static func values(for variables: Set<MacVariable>) -> [String: TemplateValue] {
        var out: [String: TemplateValue] = [:]
        for variable in variables where !variable.isTime { out[variable.rawValue] = read(variable) }
        return out
    }

    static func read(_ variable: MacVariable) -> TemplateValue {
        switch variable {
        case .battery: return battery()
        case .appearance: return .string(isDark ? "dark" : "light")
        case .lowPower: return .bool(ProcessInfo.processInfo.isLowPowerModeEnabled)
        case .sound: return sound()
        case .time, .hour, .timeSeconds: return .null
        }
    }

    private static var isDark: Bool {
        MainActor.assumeIsolated {
            NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
    }

    static func battery() -> TemplateValue {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return .object(["present": .bool(false)])
        }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let capacity = description[kIOPSCurrentCapacityKey] as? Double ?? 0
            let maximum = description[kIOPSMaxCapacityKey] as? Double ?? 100
            return batteryValue(level: maximum > 0 ? capacity / maximum * 100 : 0,
                                charging: description[kIOPSIsChargingKey] as? Bool ?? false,
                                pluggedIn: description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return .object(["present": .bool(false)])
    }

    static func batteryValue(level: Double, charging: Bool, pluggedIn: Bool) -> TemplateValue {
        .object(["present": .bool(true), "level": .number(min(100, max(0, level.rounded()))),
                 "charging": .bool(charging), "plugged_in": .bool(pluggedIn)])
    }

    static func sound() -> TemplateValue {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != AudioObjectID(kAudioObjectUnknown) else {
            return .object(["volume": .number(0), "muted": .bool(false)])
        }
        func float(_ selector: AudioObjectPropertySelector, element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> Float32? {
            var property = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
            guard AudioObjectHasProperty(device, &property) else { return nil }
            var value = Float32(0)
            var size = UInt32(MemoryLayout<Float32>.size)
            return AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr ? value : nil
        }
        // The main volume macOS shows, or else the average of what a device offers per channel.
        let channels = [1, 2].compactMap { float(kAudioDevicePropertyVolumeScalar, element: AudioObjectPropertyElement($0)) }
        let volume = float(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            ?? (channels.isEmpty ? 0 : channels.reduce(0, +) / Float32(channels.count))
        var mute = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        var muted = UInt32(0)
        var mutedSize = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectHasProperty(device, &mute) { _ = AudioObjectGetPropertyData(device, &mute, 0, nil, &mutedSize, &muted) }
        return soundValue(volume: Double(volume) * 100, muted: muted != 0)
    }

    static func soundValue(volume: Double, muted: Bool) -> TemplateValue {
        .object(["volume": .number(min(100, max(0, volume.rounded()))), "muted": .bool(muted)])
    }
}

/// One thing the Mac says it changed: listens while it exists and stops when it is let go.
@MainActor
private final class Listener {
    private var powerSource: CFRunLoopSource?
    private var observer: NSObjectProtocol?
    private var appearance: NSKeyValueObservation?
    private var sound: SoundObserver?
    private var lastAppearance: NSAppearance.Name?
    private let handler: () -> Void

    init(_ variable: MacVariable, handler: @escaping () -> Void) {
        self.handler = handler
        switch variable {
        case .battery: watchPower()
        case .appearance: watchAppearance()
        case .lowPower:
            observer = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.handler() }
            }
        case .sound: sound = SoundObserver { [weak self] in MainActor.assumeIsolated { self?.handler() } }
        case .time, .hour, .timeSeconds: break
        }
    }

    deinit {
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        if let observer { NotificationCenter.default.removeObserver(observer) }
        appearance?.invalidate()
        sound?.stop()
    }

    private func watchPower() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let listener = Unmanaged<Listener>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { listener.handler() }
        }, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        powerSource = source
    }

    private func watchAppearance() {
        let app = NSApplication.shared
        lastAppearance = app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        appearance = app.observe(\.effectiveAppearance) { [weak self] app, _ in
            MainActor.assumeIsolated {
                let now = app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
                guard let self, now != self.lastAppearance else { return }
                self.lastAppearance = now
                self.handler()
            }
        }
    }
}
