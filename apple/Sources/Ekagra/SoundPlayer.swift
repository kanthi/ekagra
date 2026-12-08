import AppKit
import Foundation

/// Plays Ekagra's offline synthesized acoustic chimes or macOS system alert sounds
/// with independent volume control.
@MainActor
enum SoundPlayer {
    static let auraChimes = ["Aura Bowl", "Soft Bell", "Warm Marimba"]
    static let systemSounds = ["Glass", "Purr", "Tink", "Pop", "Hero", "Submarine", "Ping", "Blow", "Bottle", "Morse"]
    static let allSounds = auraChimes + systemSounds

    private static var wavCache: [String: Data] = [:]
    private static var activeSound: NSSound?
    private static let cleanupDelegate = SoundCleanupDelegate()

    static func play(name: String, volume: Double) {
        let clampedVolume = Float(volume.isFinite ? min(max(volume, 0.1), 1.0) : 0.7)
        let sound: NSSound?
        if auraChimes.contains(name) {
            sound = NSSound(data: cachedWAV(for: name))
        } else if let sys = NSSound(named: NSSound.Name(name))?.copy() as? NSSound {
            sound = sys
        } else {
            sound = NSSound(data: cachedWAV(for: auraChimes[0]))
        }
        guard let sound else { return }
        activeSound?.delegate = nil
        activeSound?.stop()
        sound.volume = clampedVolume
        sound.delegate = cleanupDelegate
        activeSound = sound
        sound.play()
    }

    fileprivate static func didFinish(_ sound: NSSound) {
        if activeSound === sound {
            activeSound = nil
        }
    }

    static func synthesizedWAV(for name: String) -> Data {
        cachedWAV(for: name)
    }

    // MARK: - Offline Acoustic Synthesis (44.1 kHz, 16-bit mono PCM WAV)

    private static func cachedWAV(for name: String) -> Data {
        if let cached = wavCache[name] { return cached }
        let data: Data
        switch name {
        case "Soft Bell":
            data = synthesizeSoftBell()
        case "Warm Marimba":
            data = synthesizeWarmMarimba()
        default:
            data = synthesizeAuraBowl()
        }
        wavCache[name] = data
        return data
    }

    /// Warm Tibetan singing bowl: A4 fundamental with gentle inharmonic shimmer and slow acoustic beat.
    private static func synthesizeAuraBowl() -> Data {
        let sr = 44_100.0
        let duration = 2.1
        let n = Int(sr * duration)
        var samples = [Double](repeating: 0, count: n)
        let f0 = 432.0
        for i in 0..<n {
            let t = Double(i) / sr
            let attack = smoothstep(0, 0.022, t)
            let tail = 1.0 - smoothstep(duration - 0.08, duration, t)
            let beat = 0.90 + 0.10 * sin(2 * .pi * 1.8 * t)
            let p1 = 0.62 * exp(-t * 1.45) * sin(2 * .pi * f0 * t)
            let p2 = 0.24 * exp(-t * 2.2) * sin(2 * .pi * (f0 * 1.5) * t)
            let p3 = 0.14 * exp(-t * 3.1) * sin(2 * .pi * (f0 * 2.756) * t)
            samples[i] = (p1 + p2 + p3) * attack * tail * beat
        }
        return encodeWAV(samples: samples, sampleRate: Int(sr), targetPeak: 0.56)
    }

    /// Pure crystalline meditation bell: soft mallet attack with airy octave harmonics.
    private static func synthesizeSoftBell() -> Data {
        let sr = 44_100.0
        let duration = 1.55
        let n = Int(sr * duration)
        var samples = [Double](repeating: 0, count: n)
        let f0 = 528.0
        for i in 0..<n {
            let t = Double(i) / sr
            let attack = smoothstep(0, 0.008, t)
            let tail = 1.0 - smoothstep(duration - 0.06, duration, t)
            let p1 = 0.68 * exp(-t * 2.1) * sin(2 * .pi * f0 * t)
            let p2 = 0.22 * exp(-t * 3.8) * sin(2 * .pi * (f0 * 2.0) * t)
            let p3 = 0.10 * exp(-t * 6.5) * sin(2 * .pi * (f0 * 3.01) * t)
            samples[i] = (p1 + p2 + p3) * attack * tail
        }
        return encodeWAV(samples: samples, sampleRate: Int(sr), targetPeak: 0.54)
    }

    /// Two-note warm wooden marimba interval (C5 -> G5): calm, grounded transition cue.
    private static func synthesizeWarmMarimba() -> Data {
        let sr = 44_100.0
        let duration = 1.25
        let n = Int(sr * duration)
        var samples = [Double](repeating: 0, count: n)
        let notes: [(start: Double, freq: Double, amp: Double)] = [
            (0.00, 523.25, 0.85), // C5
            (0.14, 783.99, 1.00), // G5
        ]
        for i in 0..<n {
            let t = Double(i) / sr
            let tail = 1.0 - smoothstep(duration - 0.05, duration, t)
            var sum = 0.0
            for note in notes where t >= note.start {
                let dt = t - note.start
                let env = smoothstep(0, 0.005, dt)
                let fundamental = 0.78 * exp(-dt * 4.2) * sin(2 * .pi * note.freq * dt)
                let overtone = 0.22 * exp(-dt * 18.0) * sin(2 * .pi * (note.freq * 4.0) * dt)
                sum += note.amp * env * (fundamental + overtone)
            }
            samples[i] = sum * tail
        }
        return encodeWAV(samples: samples, sampleRate: Int(sr), targetPeak: 0.56)
    }

    private static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    private static func encodeWAV(samples: [Double], sampleRate: Int, targetPeak: Double) -> Data {
        let peak = samples.reduce(0.0) { max($0, abs($1)) }
        let scale = peak > 0 ? (targetPeak / peak) : 1.0

        let dataSize = samples.count * 2
        var data = Data(capacity: 44 + dataSize)

        func appendASCII(_ s: String) { data.append(contentsOf: s.utf8) }
        func appendU32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendU16(_ v: UInt16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendU32(UInt32(36 + dataSize))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendU32(16)                         // PCM chunk size
        appendU16(1)                          // PCM format
        appendU16(1)                          // Mono
        appendU32(UInt32(sampleRate))
        appendU32(UInt32(sampleRate * 2))     // Byte rate
        appendU16(2)                          // Block align
        appendU16(16)                         // Bits per sample
        appendASCII("data")
        appendU32(UInt32(dataSize))

        for s in samples {
            let clamped = min(max(s * scale, -1.0), 1.0)
            var pcm = Int16((clamped * 32767.0).rounded()).littleEndian
            withUnsafeBytes(of: &pcm) { data.append(contentsOf: $0) }
        }
        return data
    }
}

private final class SoundCleanupDelegate: NSObject, NSSoundDelegate {
    func sound(_ sound: NSSound, didFinishPlaying flag: Bool) {
        MainActor.assumeIsolated {
            SoundPlayer.didFinish(sound)
        }
    }
}
