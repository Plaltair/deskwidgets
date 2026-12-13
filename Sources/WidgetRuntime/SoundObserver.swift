import AudioToolbox
import CoreAudio

/// Hears Core Audio say that the output volume, the mute or the output device changed.
/// It only listens: nothing is recorded and no permission is needed.
final class SoundObserver {
    private typealias Listener = (object: AudioObjectID, address: AudioObjectPropertyAddress,
                                  block: AudioObjectPropertyListenerBlock)

    private let handler: () -> Void
    private var defaultDevice: Listener?
    private var deviceListeners: [Listener] = []

    /// - Parameter handler: Called on the main queue.
    init(handler: @escaping () -> Void) {
        self.handler = handler
        defaultDevice = listen(AudioObjectID(kAudioObjectSystemObject),
                               Self.address(kAudioHardwarePropertyDefaultOutputDevice,
                                            kAudioObjectPropertyScopeGlobal)) { [weak self] in
            self?.listenToDevice()
            self?.handler()
        }
        listenToDevice()
    }

    func stop() {
        remove(deviceListeners + (defaultDevice.map { [$0] } ?? []))
        deviceListeners = []
        defaultDevice = nil
    }

    /// Volume and mute belong to a device, so they are listened to again when the output moves.
    private func listenToDevice() {
        remove(deviceListeners)
        deviceListeners = []
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                         &size, &device) == noErr,
              device != AudioObjectID(kAudioObjectUnknown) else { return }
        // The main volume macOS shows, then what a device may offer instead: its own, per channel.
        var wanted = [Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume),
                      Self.address(kAudioDevicePropertyMute)]
        wanted += (0...2).map { Self.address(kAudioDevicePropertyVolumeScalar, element: $0) }
        for var property in wanted where AudioObjectHasProperty(device, &property) {
            if let listener = listen(device, property, { [weak self] in self?.handler() }) {
                deviceListeners.append(listener)
            }
        }
    }

    private func listen(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress,
                        _ action: @escaping () -> Void) -> Listener? {
        var address = address
        let block: AudioObjectPropertyListenerBlock = { _, _ in action() }
        guard AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr else { return nil }
        return (object, address, block)
    }

    private func remove(_ listeners: [Listener]) {
        for var listener in listeners {
            AudioObjectRemovePropertyListenerBlock(listener.object, &listener.address, .main, listener.block)
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput,
                                element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain)
        -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }
}
