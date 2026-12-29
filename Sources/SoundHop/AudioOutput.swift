import CoreAudio
import Foundation

struct OutputDevice: Identifiable, Equatable {
    let objectID: AudioObjectID
    let uid: String
    let name: String
    let transport: UInt32

    var id: String { uid }

    var symbol: String {
        let lower = name.lowercased()
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("headphone") || lower.contains("headset") { return "headphones" }
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "headphones"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "display"
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        default: return "hifispeaker"
        }
    }
}

/// Thin wrapper over the CoreAudio calls for listing and switching outputs.
enum AudioOutput {
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func uint32(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var addr = address(selector, scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func devices() -> [OutputDevice] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        // The list may have shrunk between the two calls.
        ids = Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))

        return ids.compactMap { id in
            guard uint32(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeOutput) == 1,
                  uint32(id, kAudioDevicePropertyIsHidden) != 1,
                  let uid = string(id, kAudioDevicePropertyDeviceUID),
                  let name = string(id, kAudioObjectPropertyName)
            else { return nil }
            return OutputDevice(objectID: id, uid: uid, name: name,
                                transport: uint32(id, kAudioDevicePropertyTransportType) ?? 0)
        }
        .sorted { ($0.name.lowercased(), $0.uid) < ($1.name.lowercased(), $1.uid) }
    }

    static func currentID() -> AudioObjectID? {
        uint32(system, kAudioHardwarePropertyDefaultOutputDevice)
    }

    static func setCurrent(_ device: OutputDevice) -> Bool {
        // Alert sounds move too, but only if they were already following the main output.
        let alertsFollow = uint32(system, kAudioHardwarePropertyDefaultSystemOutputDevice) == currentID()
        guard setDefault(kAudioHardwarePropertyDefaultOutputDevice, device.objectID) else { return false }
        if alertsFollow { _ = setDefault(kAudioHardwarePropertyDefaultSystemOutputDevice, device.objectID) }
        return true
    }

    private static func setDefault(_ selector: AudioObjectPropertySelector, _ id: AudioObjectID) -> Bool {
        var addr = address(selector)
        var value = id
        return AudioObjectSetPropertyData(system, &addr, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &value) == noErr
    }

    /// Calls `handler` on the main queue when devices come or go, or the output changes.
    static func observe(_ handler: @escaping () -> Void) {
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
            var addr = address(selector)
            AudioObjectAddPropertyListenerBlock(system, &addr, .main) { _, _ in handler() }
        }
    }
}
