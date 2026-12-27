import AppKit
import AudioToolbox
import CoreAudio

/// The volume of the current sound output, read and set through Core Audio.
/// Follows changes made elsewhere (keyboard keys, Control Center) while active.
@MainActor
final class VolumeService: ObservableObject {
    static let shared = VolumeService()

    /// 0…1
    @Published private(set) var volume: Double = 0
    @Published private(set) var muted = false
    @Published private(set) var deviceName = ""
    /// False for outputs without a volume of their own (some HDMI displays).
    @Published private(set) var adjustable = true

    private var device = AudioObjectID(kAudioObjectUnknown)
    private var active = false
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var valueListener: AudioObjectPropertyListenerBlock?

    private init() {}

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        if value {
            listenForDevice()
            attach(to: Self.defaultOutput())
        } else {
            detach()
            removeDeviceListener()
        }
    }

    // MARK: Changing

    func set(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        volume = clamped
        guard device != kAudioObjectUnknown else { return }
        var scalar = Float32(clamped)
        if var address = Self.mainVolumeAddress(device) {
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &scalar)
        } else {
            for channel in Self.channels(device) {
                var address = Self.address(kAudioDevicePropertyVolumeScalar, element: channel)
                AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &scalar)
            }
        }
        if muted, clamped > 0 { setMuted(false) }
    }

    func nudge(by delta: Double) {
        set(volume + delta)
    }

    func toggleMute() {
        setMuted(!muted)
    }

    private func setMuted(_ value: Bool) {
        muted = value
        guard device != kAudioObjectUnknown else { return }
        var address = Self.address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &address) else { return }
        var flag: UInt32 = value ? 1 : 0
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &flag)
    }

    // MARK: Reading

    private func read() {
        guard device != kAudioObjectUnknown else { return }
        deviceName = DemoStage.isOn ? "MacBook" : Self.name(of: device)
        if var address = Self.mainVolumeAddress(device) {
            volume = Double(Self.float(device, &address) ?? 0)
            adjustable = true
        } else {
            let values = Self.channels(device).compactMap { channel -> Float32? in
                var address = Self.address(kAudioDevicePropertyVolumeScalar, element: channel)
                return Self.float(device, &address)
            }
            adjustable = !values.isEmpty
            volume = values.isEmpty ? 1 : Double(values.reduce(0, +) / Float32(values.count))
        }
        var muteAddress = Self.address(kAudioDevicePropertyMute)
        if AudioObjectHasProperty(device, &muteAddress) {
            var flag: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &flag)
            muted = flag != 0
        } else {
            muted = false
        }
    }

    // MARK: Listening

    private func listenForDevice() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.active else { return }
                    self.attach(to: Self.defaultOutput())
                }
            }
        }
        deviceListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
    }

    private func removeDeviceListener() {
        guard let block = deviceListener else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
        deviceListener = nil
    }

    private func attach(to newDevice: AudioObjectID) {
        detach()
        device = newDevice
        guard device != kAudioObjectUnknown else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.read() }
            }
        }
        valueListener = block
        for var address in Self.watchedAddresses(device) {
            AudioObjectAddPropertyListenerBlock(device, &address, .main, block)
        }
        read()
    }

    private func detach() {
        guard device != kAudioObjectUnknown, let block = valueListener else { return }
        for var address in Self.watchedAddresses(device) {
            AudioObjectRemovePropertyListenerBlock(device, &address, .main, block)
        }
        valueListener = nil
        device = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Core Audio helpers

    private static func address(_ selector: AudioObjectPropertySelector, element: UInt32 = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
    }

    private static func defaultOutput() -> AudioObjectID {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return device
    }

    /// The single volume control most outputs offer (what the volume keys change).
    private static func mainVolumeAddress(_ device: AudioObjectID) -> AudioObjectPropertyAddress? {
        var address = self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        if AudioObjectHasProperty(device, &address) { return address }
        address = self.address(kAudioDevicePropertyVolumeScalar)
        return AudioObjectHasProperty(device, &address) ? address : nil
    }

    private static func channels(_ device: AudioObjectID) -> [UInt32] {
        [1, 2].filter { channel in
            var address = address(kAudioDevicePropertyVolumeScalar, element: channel)
            return AudioObjectHasProperty(device, &address)
        }
    }

    private static func watchedAddresses(_ device: AudioObjectID) -> [AudioObjectPropertyAddress] {
        var list = [address(kAudioDevicePropertyMute)]
        if let main = mainVolumeAddress(device) { list.append(main) }
        list += channels(device).map { address(kAudioDevicePropertyVolumeScalar, element: $0) }
        return list
    }

    private static func float(_ device: AudioObjectID, _ address: inout AudioObjectPropertyAddress) -> Float32? {
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    private static func name(of device: AudioObjectID) -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name)
        guard status == noErr, let name else { return "" }
        return name.takeRetainedValue() as String
    }
}
