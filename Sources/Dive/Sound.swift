import CoreAudio
import Darwin

/// What the Mac's speakers do.
enum Sound {
    /// Another app plays sound now. Sthyra's own replies and its open microphone do not count.
    static var playing: Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        if let apps: [AudioObjectID] = list(system, kAudioHardwarePropertyProcessObjectList) {
            return apps.contains { app in
                let pid: pid_t? = list(app, kAudioProcessPropertyPID)?.first, on: UInt32? = list(app, kAudioProcessPropertyIsRunningOutput)?.first
                // Siri's listener in macOS switches on beside any sound, and stays on a while after it.
                return pid != getpid() && on == 1 && bundle(app) != "com.apple.CoreSpeech"
            }
        }
        // Before macOS 14.2 only the speakers themselves can be asked.
        guard let out: AudioObjectID = list(system, kAudioHardwarePropertyDefaultOutputDevice)?.first else { return false }
        let on: UInt32? = list(out, kAudioDevicePropertyDeviceIsRunningSomewhere)?.first
        return on == 1
    }

    private static func bundle(_ app: AudioObjectID) -> String? {
        var at = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size), name: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(app, &at, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func list<T: BinaryInteger>(_ object: AudioObjectID, _ what: AudioObjectPropertySelector) -> [T]? {
        var at = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), size = UInt32(0)
        guard AudioObjectHasProperty(object, &at), AudioObjectGetPropertyDataSize(object, &at, 0, nil, &size) == noErr else { return nil }
        var values = [T](repeating: 0, count: Int(size) / MemoryLayout<T>.size)
        guard AudioObjectGetPropertyData(object, &at, 0, nil, &size, &values) == noErr else { return nil }
        return values
    }
}
