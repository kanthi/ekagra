import CoreAudio
import CoreGraphics
import CoreMediaIO
import Foundation

/// Read-only, App-Sandbox-safe hardware awareness for smart breaks:
/// - Active call detection via CoreAudio (microphone input stream active) and CoreMediaIO (camera active).
/// - User inactivity detection via CoreGraphics HID idle time.
/// Uses zero private APIs and triggers zero macOS TCC permission prompts.
enum SmartAwareness {
    /// Returns true if any audio input device (microphone) or camera is currently active somewhere on the system.
    static func isCallActive() -> Bool {
        isMicrophoneActive() || isCameraActive()
    }

    /// Seconds since the last keyboard, mouse, trackpad, or scroll event in the current login session.
    static func idleSeconds() -> TimeInterval {
        let types: [CGEventType] = [
            .keyDown,
            .flagsChanged,
            .mouseMoved,
            .leftMouseDown,
            .rightMouseDown,
            .scrollWheel,
        ]
        var best: TimeInterval = .greatestFiniteMagnitude
        for type in types {
            let secs = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
            if secs.isFinite, secs >= 0, secs < best {
                best = secs
            }
        }
        return best.isFinite && best < .greatestFiniteMagnitude ? best : 0
    }

    // MARK: - CoreAudio (Microphone)

    private static func isMicrophoneActive() -> Bool {
        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &devicesAddr, 0, nil, &dataSize
        ) == noErr, dataSize >= UInt32(MemoryLayout<AudioDeviceID>.size) else {
            return false
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &devicesAddr, 0, nil, &dataSize, &devices
        ) == noErr else {
            return false
        }

        for device in devices {
            guard hasStreams(device, scope: kAudioObjectPropertyScopeInput) else { continue }
            // Prefer input-scoped running check so combo USB DACs playing music don't false-positive.
            if isDeviceRunning(device, scope: kAudioObjectPropertyScopeInput) {
                return true
            }
            // Pure input devices (e.g., Built-in Mic) may report running on global scope.
            if !hasStreams(device, scope: kAudioObjectPropertyScopeOutput),
               isDeviceRunning(device, scope: kAudioObjectPropertyScopeGlobal) {
                return true
            }
        }
        return false
    }

    private static func hasStreams(_ device: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr else { return false }
        return size > 0
    }

    private static func isDeviceRunning(_ device: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(device, &addr) else { return false }
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }

    // MARK: - CoreMediaIO (Camera)

    private static func isCameraActive() -> Bool {
        var devicesAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(
            CMIOObjectID(kCMIOObjectSystemObject), &devicesAddr, 0, nil, &dataSize
        ) == noErr, dataSize >= UInt32(MemoryLayout<CMIODeviceID>.size) else {
            return false
        }
        let count = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        var devices = [CMIODeviceID](repeating: 0, count: count)
        var dataUsed: UInt32 = 0
        guard CMIOObjectGetPropertyData(
            CMIOObjectID(kCMIOObjectSystemObject), &devicesAddr, 0, nil, dataSize, &dataUsed, &devices
        ) == noErr else {
            return false
        }

        let actualCount = min(count, Int(dataUsed) / MemoryLayout<CMIODeviceID>.size)
        for i in 0..<actualCount {
            var runAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard)
            )
            var running: UInt32 = 0
            var used: UInt32 = 0
            let status = CMIOObjectGetPropertyData(
                devices[i], &runAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &running
            )
            if status == noErr, running != 0 {
                return true
            }
        }
        return false
    }
}
