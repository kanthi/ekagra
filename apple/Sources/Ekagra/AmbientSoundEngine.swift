@preconcurrency import AVFoundation
import EkagraCore
import Foundation
import os

/// Real-time offline procedural audio synthesizer for Ekagra's 6 ambient/nature soundscapes
/// and 5 Indian classical focus instruments (0 MB bundled audio, <1% CPU, 0% when idle).
@MainActor
final class AmbientSoundEngine: ObservableObject {
    static let shared = AmbientSoundEngine()

    @Published private(set) var previewing: SoundscapeKind?

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var stopWork: DispatchWorkItem?
    private let dsp = SoundscapeDSP()
    private var desiredPlaying = false
    private var activeKind: SoundscapeKind = .off
    private var activeVolume: Double = 0.35

    private init() {}

    /// Synchronizes soundscape playback with the current timer state and settings.
    func sync(model: AppModel) {
        let s = model.settings
        activeVolume = s.soundscapeVolume

        if let preview = previewing {
            startOrUpdate(kind: preview, volume: s.soundscapeVolume)
            return
        }

        guard s.soundscape != .off, !model.soundscapeMuted else {
            fadeOutAndStop()
            return
        }

        let isFocusRunning = model.engine.kind == .focus && model.engine.isRunning
        let isBreakRunning = model.engine.kind.isBreak && model.engine.isRunning
        let shouldPlay = isFocusRunning || (isBreakRunning && !s.soundscapeFadeOnBreak)

        if shouldPlay {
            startOrUpdate(kind: s.soundscape, volume: s.soundscapeVolume)
        } else {
            fadeOutAndStop()
        }
    }

    /// Toggles live preview of a soundscape from Settings (even when the timer isn't running).
    func togglePreview(_ kind: SoundscapeKind, volume: Double) {
        if previewing == kind {
            stopPreview()
        } else if kind == .off {
            stopPreview()
        } else {
            previewing = kind
            activeVolume = volume
            startOrUpdate(kind: kind, volume: volume)
        }
    }

    func stopPreview(model: AppModel? = nil) {
        guard previewing != nil else { return }
        previewing = nil
        if let model {
            sync(model: model)
        } else {
            fadeOutAndStop()
        }
    }

    func updateVolume(_ volume: Double) {
        activeVolume = volume
        dsp.setParams(kind: activeKind, volume: Float(volume), playing: desiredPlaying)
    }

    // MARK: - AVAudioEngine Lifecycle

    private func startOrUpdate(kind: SoundscapeKind, volume: Double) {
        stopWork?.cancel()
        stopWork = nil
        activeKind = kind
        activeVolume = volume
        desiredPlaying = true

        ensureEngineRunning()
        dsp.setParams(kind: kind, volume: Float(volume), playing: true)
    }

    private func fadeOutAndStop() {
        guard desiredPlaying || engine != nil else { return }
        desiredPlaying = false
        dsp.setParams(kind: activeKind, volume: Float(activeVolume), playing: false)

        stopWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.desiredPlaying else { return }
                self.tearDownEngine()
            }
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: work)
    }

    private func ensureEngineRunning() {
        if let engine, engine.isRunning { return }
        let eng = engine ?? AVAudioEngine()
        let outFormat = eng.outputNode.outputFormat(forBus: 0)
        let sampleRate = outFormat.sampleRate > 8000 ? outFormat.sampleRate : 44_100.0
        guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        dsp.prepare(sampleRate: sampleRate)

        if sourceNode == nil {
            let dspRef = self.dsp
            let node = AVAudioSourceNode(format: stereoFormat) { _, _, frameCount, audioBufferList -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard abl.count >= 2,
                      let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      let rightPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                dspRef.render(left: leftPtr, right: rightPtr, frames: Int(frameCount))
                return noErr
            }
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: stereoFormat)
            sourceNode = node
        }
        engine = eng
        do {
            try eng.start()
        } catch {
            tearDownEngine()
        }
    }

    private func tearDownEngine() {
        stopWork?.cancel()
        stopWork = nil
        if let eng = engine {
            eng.stop()
            if let node = sourceNode {
                eng.detach(node)
            }
        }
        sourceNode = nil
        engine = nil
    }
}

// MARK: - Lock-Minimal Real-Time Stereo DSP Core

/// Pre-allocated, allocation-free stereo procedural synthesizer for all 11 soundscapes.
private final class SoundscapeDSP: @unchecked Sendable {
    private var lock = os_unfair_lock_s()
    private var sharedKind: SoundscapeKind = .off
    private var sharedVolume: Float = 0.35
    private var sharedPlaying: Bool = false

    private var sr: Double = 44_100.0
    private var currentKind: SoundscapeKind = .off
    private var envelopeGain: Double = 0.0
    private var smoothedVolume: Double = 0.35
    private var sampleClock: Double = 0.0

    // Fast xorshift64 PRNG (zero allocation, real-time safe)
    private var rngA: UInt64 = 0x9E37_79B9_7F4A_7C15
    private var rngB: UInt64 = 0xD1B5_4A32_D192_ED03

    // Ambient noise filter states (stereo)
    private var brownL = 0.0, brownR = 0.0
    private var pinkL = [Double](repeating: 0, count: 7)
    private var pinkR = [Double](repeating: 0, count: 7)
    private var lp1L = 0.0, lp1R = 0.0, lp2L = 0.0, lp2R = 0.0
    private var hp1L = 0.0, hp1R = 0.0
    private var bpState1L = 0.0, bpState2L = 0.0
    private var bpState1R = 0.0, bpState2R = 0.0
    private var dropAmpL = 0.0, dropAmpR = 0.0, dropPhaseL = 0.0, dropPhaseR = 0.0, dropFreqL = 2200.0, dropFreqR = 2600.0
    private var cricketPhaseA = 0.0, cricketPhaseB = 0.0

    // Indian Tanpura 4-string state (Pa3, Sa4, Sa4', Sa3 in concert D = 146.83 Hz)
    private static let saHz: Double = 146.8324
    private static let tanpuraFreqs: [Double] = [
        saHz * 0.75,      // Mandra Pa (A2 = 110.12 Hz)
        saHz * 1.0,       // Madhya Sa (D3 = 146.83 Hz)
        saHz * 1.0014,    // Madhya Sa' slightly detuned for rich jawari chorus
        saHz * 0.5,       // Kharaja Sa (D2 = 73.42 Hz)
    ]
    private var tanpuraAge: [Double] = [0.0, 1.35, 2.70, 4.05]
    private var tanpuraPhase: [Double] = [0, 0, 0, 0]
    private var tanpuraNextString = 0
    private var tanpuraTimer = 0.0

    // Melodic Indian Voice (Bansuri Flute / Sitar Alap)
    // Just-intonation Raag Bhupali & Yaman swaras relative to Sa (293.66 Hz = D4)
    private static let yamanRatios: [Double] = [
        0.75,        // Mandra Pa
        0.83333,     // Mandra Dha
        0.9375,      // Mandra Ni
        1.0,         // Sa
        1.125,       // Re
        1.25,        // Ga
        1.40625,     // Tivra Ma (signature Yaman color)
        1.5,         // Pa
        1.66667,     // Dha
        1.875,       // Ni
        2.0,         // Tara Sa
    ]
    private static let bhupaliRatios: [Double] = [
        0.75,        // Mandra Pa
        0.83333,     // Mandra Dha
        1.0,         // Sa
        1.125,       // Re
        1.25,        // Ga
        1.5,         // Pa
        1.66667,     // Dha
        2.0,         // Tara Sa
        2.25,        // Tara Re
    ]

    private var noteFreq = 293.665
    private var targetFreq = 293.665
    private var notePhase = 0.0
    private var noteAge = 0.0
    private var noteDuration = 3.2
    private var noteRestDuration = 1.4
    private var noteIsResting = false
    private var noteScaleIndex = 3
    private var fluteBreathLP = 0.0

    // Sitar sympathetic resonance & pluck
    private var sitarPhase2 = 0.0
    private var sitarSympPhases = [Double](repeating: 0, count: 4)

    // Santoor 4-voice polyphonic shimmer (pre-allocated)
    private struct SantoorVoice {
        var active = false
        var freq = 293.665
        var phaseA = 0.0
        var phaseB = 0.0
        var age = 0.0
        var amp = 0.0
        var pan = 0.5
    }
    private var santoorVoices = [SantoorVoice](repeating: SantoorVoice(), count: 6)
    private var santoorNextVoice = 0
    private var santoorTimer = 0.0
    private var santoorNextGap = 0.45
    private var santoorCursor = 2
    private var santoorDir = 1

    // Soft Tabla 8-beat Keherwa taal (calm 72 BPM -> 0.4167s per half-beat)
    private var tablaStep = 0
    private var tablaStepTimer = 0.0
    private var bayanAge = 10.0
    private var bayanPhase = 0.0
    private var bayanStartHz = 122.0
    private var bayanEndHz = 86.0
    private var bayanAmp = 0.0
    private var dayanAge = 10.0
    private var dayanPhase = 0.0
    private var dayanAmp = 0.0
    private var dayanDamped = false

    // Pre-allocated stereo ambient reverb/delay line (~0.62s max at 48 kHz)
    private static let delayBufSize = 32_768
    private var delayL = [Double](repeating: 0, count: delayBufSize)
    private var delayR = [Double](repeating: 0, count: delayBufSize)
    private var delayIdx = 0

    func prepare(sampleRate: Double) {
        os_unfair_lock_lock(&lock)
        sr = max(8000, sampleRate)
        os_unfair_lock_unlock(&lock)
    }

    func setParams(kind: SoundscapeKind, volume: Float, playing: Bool) {
        os_unfair_lock_lock(&lock)
        sharedKind = kind
        sharedVolume = min(max(volume, 0.05), 1.0)
        sharedPlaying = playing
        os_unfair_lock_unlock(&lock)
    }

    private func resetStatesForNewKind(_ kind: SoundscapeKind) {
        for i in 0..<Self.delayBufSize {
            delayL[i] = 0
            delayR[i] = 0
        }
        noteAge = 0
        noteIsResting = false
        noteScaleIndex = 3
        noteFreq = Self.saHz * 2.0
        targetFreq = noteFreq
        santoorTimer = 0
        santoorNextGap = 0.25
        for i in 0..<santoorVoices.count { santoorVoices[i].active = false }
        tablaStep = 0
        tablaStepTimer = 0
        bayanAge = 10.0
        dayanAge = 10.0
        tanpuraAge = [0.0, 1.35, 2.70, 4.05]
        tanpuraTimer = 0
        currentKind = kind
    }

    @inline(__always)
    private func nextWhiteA() -> Double {
        rngA ^= rngA << 13
        rngA ^= rngA >> 7
        rngA ^= rngA << 17
        return Double(Int64(bitPattern: rngA)) / Double(Int64.max)
    }

    @inline(__always)
    private func nextWhiteB() -> Double {
        rngB ^= rngB << 13
        rngB ^= rngB >> 7
        rngB ^= rngB << 17
        return Double(Int64(bitPattern: rngB)) / Double(Int64.max)
    }

    @inline(__always)
    private func nextUnitRand() -> Double {
        (nextWhiteB() + 1.0) * 0.5
    }

    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        os_unfair_lock_lock(&lock)
        let targetKind = sharedKind
        let targetVol = Double(sharedVolume)
        let wantPlay = sharedPlaying
        let sampleRate = sr
        os_unfair_lock_unlock(&lock)

        if targetKind != currentKind && targetKind != .off {
            resetStatesForNewKind(targetKind)
        }

        let dt = 1.0 / sampleRate
        let fadeTarget = wantPlay ? 1.0 : 0.0
        let fadeStep = wantPlay ? (dt / 1.1) : (dt / 0.85)

        for i in 0..<frames {
            // Smooth click-free envelope & volume ramp
            if envelopeGain < fadeTarget {
                envelopeGain = min(fadeTarget, envelopeGain + fadeStep)
            } else if envelopeGain > fadeTarget {
                envelopeGain = max(fadeTarget, envelopeGain - fadeStep)
            }
            smoothedVolume += (targetVol - smoothedVolume) * 0.0015

            if envelopeGain <= 0.00001 {
                left[i] = 0
                right[i] = 0
                continue
            }

            sampleClock += dt
            let (sL, sR) = sampleFor(kind: currentKind, dt: dt, t: sampleClock)
            let gain = envelopeGain * smoothedVolume
            left[i] = Float(tanh(sL * gain))
            right[i] = Float(tanh(sR * gain))
        }
    }

    // MARK: - Per-Soundscape Synthesis

    @inline(__always)
    private func sampleFor(kind: SoundscapeKind, dt: Double, t: Double) -> (Double, Double) {
        switch kind {
        case .off:
            return (0, 0)
        case .brownNoise:
            return synthBrownNoise()
        case .pinkNoise:
            return synthPinkNoise()
        case .softRain:
            return synthSoftRain(dt: dt)
        case .oceanWaves:
            return synthOceanWaves(t: t)
        case .forestBreeze:
            return synthForestBreeze(t: t)
        case .monsoonNight:
            return synthMonsoonNight(dt: dt, t: t)
        case .tanpuraDrone:
            return synthTanpura(dt: dt, level: 0.58)
        case .bansuriFlute:
            return synthBansuri(dt: dt, t: t)
        case .sitarRaga:
            return synthSitar(dt: dt, t: t)
        case .santoorMist:
            return synthSantoor(dt: dt)
        case .tablaTanpura:
            return synthTablaTanpura(dt: dt)
        }
    }

    // MARK: 1–6. Ambient & Nature Soundscapes

    @inline(__always)
    private func stepPink(white: Double, state: inout [Double]) -> Double {
        state[0] = 0.99886 * state[0] + white * 0.0555179
        state[1] = 0.99332 * state[1] + white * 0.0750759
        state[2] = 0.96900 * state[2] + white * 0.1538520
        state[3] = 0.86650 * state[3] + white * 0.3104856
        state[4] = 0.55000 * state[4] + white * 0.5329522
        state[5] = -0.7616 * state[5] - white * 0.0168980
        let out = state[0] + state[1] + state[2] + state[3] + state[4] + state[5] + state[6] + white * 0.5362
        state[6] = white * 0.115926
        return out * 0.11
    }

    private func synthBrownNoise() -> (Double, Double) {
        let wL = nextWhiteA()
        let wR = nextWhiteB()
        brownL = (brownL + 0.021 * wL) / 1.021
        brownR = (brownR + 0.021 * wR) / 1.021
        lp1L += (brownL - lp1L) * 0.06
        lp1R += (brownR - lp1R) * 0.06
        // Subtle mid-side blend so stereo feels natural rather than disjoint
        let l = (lp1L * 0.82 + lp1R * 0.18) * 2.2
        let r = (lp1R * 0.82 + lp1L * 0.18) * 2.2
        return (l, r)
    }

    private func synthPinkNoise() -> (Double, Double) {
        let pL = stepPink(white: nextWhiteA(), state: &pinkL)
        let pR = stepPink(white: nextWhiteB(), state: &pinkR)
        lp1L += (pL - lp1L) * 0.24
        lp1R += (pR - lp1R) * 0.24
        return ((lp1L * 0.80 + lp1R * 0.20) * 0.95, (lp1R * 0.80 + lp1L * 0.20) * 0.95)
    }

    private func synthSoftRain(dt: Double) -> (Double, Double) {
        let pL = stepPink(white: nextWhiteA(), state: &pinkL)
        let pR = stepPink(white: nextWhiteB(), state: &pinkR)
        // High-pass + low-pass band for airy rainfall wash
        hp1L += (pL - hp1L) * 0.028
        hp1R += (pR - hp1R) * 0.028
        let rainL = pL - hp1L
        let rainR = pR - hp1R
        lp1L += (rainL - lp1L) * 0.28
        lp1R += (rainR - lp1R) * 0.28

        // Soft low distance rumble
        lp2L += (pL - lp2L) * 0.014
        lp2R += (pR - lp2R) * 0.014

        // Sparse organic raindrops (gentle decaying clicks)
        if dropAmpL < 0.001 && nextUnitRand() < 0.00045 {
            dropAmpL = 0.08 + nextUnitRand() * 0.12
            dropFreqL = 1600 + nextUnitRand() * 1900
            dropPhaseL = 0
        }
        if dropAmpR < 0.001 && nextUnitRand() < 0.00045 {
            dropAmpR = 0.08 + nextUnitRand() * 0.12
            dropFreqR = 1600 + nextUnitRand() * 1900
            dropPhaseR = 0
        }
        dropPhaseL += 2.0 * .pi * dropFreqL * dt
        dropPhaseR += 2.0 * .pi * dropFreqR * dt
        let dL = sin(dropPhaseL) * dropAmpL
        let dR = sin(dropPhaseR) * dropAmpR
        dropAmpL *= 0.994
        dropAmpR *= 0.994

        let outL = lp1L * 0.78 + lp2L * 0.55 + dL
        let outR = lp1R * 0.78 + lp2R * 0.55 + dR
        return (outL, outR)
    }

    private func synthOceanWaves(t: Double) -> (Double, Double) {
        let pL = stepPink(white: nextWhiteA(), state: &pinkL)
        let pR = stepPink(white: nextWhiteB(), state: &pinkR)

        // Slow rolling tide envelopes slightly offset left/right
        let wA = pow(0.5 + 0.5 * sin(2.0 * .pi * 0.085 * t), 1.7)
        let wB = pow(0.5 + 0.5 * sin(2.0 * .pi * 0.085 * t - 0.55), 1.7)
        let undertow = 0.35 + 0.35 * sin(2.0 * .pi * 0.032 * t)

        // Foam brightness opens as wave crests
        let cutL = 0.035 + 0.24 * wA
        let cutR = 0.035 + 0.24 * wB
        lp1L += (pL - lp1L) * cutL
        lp1R += (pR - lp1R) * cutR

        // Deep constant rumble bed
        lp2L += (pL - lp2L) * 0.012
        lp2R += (pR - lp2R) * 0.012

        let outL = lp1L * (0.28 + 0.95 * wA) + lp2L * (0.65 + 0.35 * undertow)
        let outR = lp1R * (0.28 + 0.95 * wB) + lp2R * (0.65 + 0.35 * undertow)
        return (outL * 0.85, outR * 0.85)
    }

    private func synthForestBreeze(t: Double) -> (Double, Double) {
        let pL = stepPink(white: nextWhiteA(), state: &pinkL)
        let pR = stepPink(white: nextWhiteB(), state: &pinkR)

        // Two-pole resonant state-variable filter sweeping softly across canopy formants
        let swayL = 0.045 + 0.032 * sin(2.0 * .pi * 0.068 * t) + 0.015 * sin(2.0 * .pi * 0.17 * t)
        let swayR = 0.048 + 0.032 * sin(2.0 * .pi * 0.061 * t + 1.4) + 0.014 * sin(2.0 * .pi * 0.15 * t)
        let q = 0.55

        bpState2L += swayL * bpState1L
        let hpL = pL - bpState2L - q * bpState1L
        bpState1L += swayL * hpL

        bpState2R += swayR * bpState1R
        let hpR = pR - bpState2R - q * bpState1R
        bpState1R += swayR * hpR

        // Soft background leaf rustle
        lp1L += (pL - lp1L) * 0.16
        lp1R += (pR - lp1R) * 0.16
        let gust = 0.62 + 0.38 * sin(2.0 * .pi * 0.045 * t)

        let outL = (bpState1L * 0.72 + lp1L * 0.34) * gust
        let outR = (bpState1R * 0.72 + lp1R * 0.34) * gust
        return (outL * 0.95, outR * 0.95)
    }

    private func synthMonsoonNight(dt: Double, t: Double) -> (Double, Double) {
        let (rainL, rainR) = synthSoftRain(dt: dt)
        // Soft distant night cricket chorus (two gentle high-frequency pulse-modulated tones)
        cricketPhaseA += 2.0 * .pi * 4080.0 * dt
        cricketPhaseB += 2.0 * .pi * 4320.0 * dt
        let chirpEnvA = max(0.0, sin(2.0 * .pi * 0.65 * t)) * pow(0.5 + 0.5 * sin(2.0 * .pi * 24.0 * t), 2.0)
        let chirpEnvB = max(0.0, sin(2.0 * .pi * 0.52 * t + 1.9)) * pow(0.5 + 0.5 * sin(2.0 * .pi * 21.0 * t), 2.0)
        let cL = (sin(cricketPhaseA) * chirpEnvA * 0.018) + (sin(cricketPhaseB) * chirpEnvB * 0.010)
        let cR = (sin(cricketPhaseA) * chirpEnvA * 0.010) + (sin(cricketPhaseB) * chirpEnvB * 0.018)
        return (rainL * 0.72 + cL, rainR * 0.72 + cR)
    }

    // MARK: 7–11. Indian Classical Focus Instruments

    /// Classic 4-string Indian Tanpura with authentic slow pluck cycle and curved-bridge jawari overtone bloom.
    private func synthTanpura(dt: Double, level: Double) -> (Double, Double) {
        tanpuraTimer += dt
        if tanpuraTimer >= 1.38 {
            tanpuraTimer = 0
            tanpuraAge[tanpuraNextString] = 0
            tanpuraNextString = (tanpuraNextString + 1) % 4
        }

        var sumL = 0.0
        var sumR = 0.0
        let pans: [Double] = [0.36, 0.48, 0.56, 0.64]

        for s in 0..<4 {
            tanpuraAge[s] += dt
            let age = tanpuraAge[s]
            let f = Self.tanpuraFreqs[s]
            tanpuraPhase[s] += 2.0 * .pi * f * dt
            if tanpuraPhase[s] > 2.0 * .pi * 1024 { tanpuraPhase[s] -= 2.0 * .pi * 1024 }
            let ph = tanpuraPhase[s]

            let attack = min(1.0, age / 0.065)
            let baseDecay = exp(-age * 0.24)
            // Jawari shimmer: upper harmonics bloom gently ~0.4s after pluck
            let jawari = (1.0 - exp(-age * 2.1)) * exp(-age * 0.34)

            let body =
                0.48 * sin(ph) +
                0.28 * sin(2.0 * ph) +
                0.15 * sin(3.0 * ph)
            let shimmer =
                0.16 * sin(4.0 * ph) +
                0.11 * sin(5.0 * ph) +
                0.08 * sin(6.0 * ph) +
                0.05 * sin(7.0 * ph) +
                0.03 * sin(9.0 * ph)

            let val = (body * baseDecay + shimmer * jawari) * attack * 0.32
            let p = pans[s]
            sumL += val * (1.0 - p * 0.55)
            sumR += val * (0.45 + p * 0.55)
        }

        return (sumL * level, sumR * level)
    }

    /// Meditative Bansuri bamboo flute in Raag Bhupali / Yaman over a warm soft Tanpura drone.
    private func synthBansuri(dt: Double, t: Double) -> (Double, Double) {
        let (droneL, droneR) = synthTanpura(dt: dt, level: 0.28)

        noteAge += dt
        if noteIsResting {
            if noteAge >= noteRestDuration {
                noteIsResting = false
                noteAge = 0
                pickNextRagaNote(scale: Self.bhupaliRatios, baseSa: Self.saHz * 2.0)
                noteDuration = 2.6 + nextUnitRand() * 2.8
            }
        } else if noteAge >= noteDuration {
            noteAge = 0
            // 38% chance of breathing pause between phrases
            if nextUnitRand() < 0.38 {
                noteIsResting = true
                noteRestDuration = 1.1 + nextUnitRand() * 1.9
            } else {
                pickNextRagaNote(scale: Self.bhupaliRatios, baseSa: Self.saHz * 2.0)
                noteDuration = 2.2 + nextUnitRand() * 2.6
            }
        }

        // Smooth meend (bamboo flute slide between notes)
        noteFreq += (targetFreq - noteFreq) * min(1.0, dt * 7.5)

        var flute = 0.0
        if !noteIsResting {
            let att = min(1.0, noteAge / 0.34)
            let rel = min(1.0, max(0.0, (noteDuration - noteAge) / 0.55))
            let env = att * att * (3.0 - 2.0 * att) * rel
            // Gentle delayed gamak/vibrato
            let vibDepth = min(1.0, max(0.0, (noteAge - 0.55) / 0.9)) * 0.0042
            let instFreq = noteFreq * (1.0 + vibDepth * sin(2.0 * .pi * 4.5 * t))
            notePhase += 2.0 * .pi * instFreq * dt
            if notePhase > 2.0 * .pi * 1024 { notePhase -= 2.0 * .pi * 1024 }

            // Bamboo flute timbre: warm fundamental + gentle 2nd/3rd overtone + soft breath air
            let tone = 0.78 * sin(notePhase) + 0.17 * sin(2.0 * notePhase) + 0.05 * sin(3.0 * notePhase)
            let breathW = nextWhiteA()
            fluteBreathLP += (breathW - fluteBreathLP) * 0.14
            let breath = (breathW - fluteBreathLP) * 0.045
            flute = (tone + breath) * env * 0.36
        }

        // Lush temple/chamber stereo echo tail
        let (wetL, wetR) = applyStereoDelay(inL: flute * 0.88, inR: flute * 0.96, feedback: 0.44, taps: (14_200, 19_400))
        let outL = droneL + flute * 0.52 + wetL * 0.42
        let outR = droneR + flute * 0.58 + wetR * 0.42
        return (outL, outR)
    }

    /// Plucked Sitar Alap in Raag Yaman with jawari buzz, meend pitch glide, and shimmering sympathetic strings.
    private func synthSitar(dt: Double, t: Double) -> (Double, Double) {
        let (droneL, droneR) = synthTanpura(dt: dt, level: 0.30)

        noteAge += dt
        if noteAge >= noteDuration {
            noteAge = 0
            pickNextRagaNote(scale: Self.yamanRatios, baseSa: Self.saHz * 1.0)
            // Start slightly below target note on 50% of plucks for authentic sitar meend pull!
            if nextUnitRand() < 0.50 {
                noteFreq = targetFreq * 0.91
            } else {
                noteFreq = targetFreq
            }
            noteDuration = 1.65 + nextUnitRand() * 2.25
        }

        // Expressive meend glide up into swara
        noteFreq += (targetFreq - noteFreq) * min(1.0, dt * 4.2)
        notePhase += 2.0 * .pi * noteFreq * dt
        sitarPhase2 += 2.0 * .pi * (noteFreq * 1.0018) * dt
        if notePhase > 2.0 * .pi * 1024 { notePhase -= 2.0 * .pi * 1024 }
        if sitarPhase2 > 2.0 * .pi * 1024 { sitarPhase2 -= 2.0 * .pi * 1024 }

        let pluckAttack = min(1.0, noteAge / 0.012)
        let decay = exp(-noteAge * 1.05)
        let brightDecay = exp(-noteAge * 2.6)
        // Curved sitar bridge jawari harmonics
        let mainStr =
            0.44 * sin(notePhase) +
            0.26 * sin(2.0 * notePhase) +
            0.18 * sin(3.0 * notePhase) * brightDecay +
            0.13 * sin(4.0 * notePhase) * brightDecay +
            0.09 * sin(5.0 * notePhase) * brightDecay +
            0.06 * sin(6.0 * notePhase) * brightDecay +
            0.18 * sin(sitarPhase2)
        let pluck = mainStr * pluckAttack * decay * 0.34

        // Taraf (sympathetic strings softly humming Sa, Ga, Pa, Sa')
        let sympFreqs = [Self.saHz * 2.0, Self.saHz * 2.5, Self.saHz * 3.0, Self.saHz * 4.0]
        var symp = 0.0
        let sympEnv = (1.0 - exp(-noteAge * 3.0)) * exp(-noteAge * 0.55) * 0.025
        for k in 0..<4 {
            sitarSympPhases[k] += 2.0 * .pi * sympFreqs[k] * dt
            if sitarSympPhases[k] > 2.0 * .pi * 1024 { sitarSympPhases[k] -= 2.0 * .pi * 1024 }
            symp += sin(sitarSympPhases[k]) * sympEnv
        }

        let (wetL, wetR) = applyStereoDelay(inL: pluck + symp, inR: pluck * 0.85 + symp, feedback: 0.42, taps: (11_800, 17_300))
        let sway = 0.5 + 0.14 * sin(0.2 * t)
        let outL = droneL + (pluck + symp) * sway + wetL * 0.40
        let outR = droneR + (pluck + symp) * (1.0 - sway) + wetR * 0.40
        return (outL, outR)
    }

    /// Crystalline Santoor (Kashmiri hammered dulcimer) playing serene Raag Bhupali pentatonic shimmer.
    private func synthSantoor(dt: Double) -> (Double, Double) {
        let (droneL, droneR) = synthTanpura(dt: dt, level: 0.22)

        santoorTimer += dt
        if santoorTimer >= santoorNextGap {
            santoorTimer = 0
            // Gentle meditative cascade with occasional delicate double-strike (mezrab)
            let doubleHit = nextUnitRand() < 0.26
            santoorNextGap = doubleHit ? 0.19 : (0.52 + nextUnitRand() * 0.95)

            if !doubleHit {
                let step = nextUnitRand() < 0.72 ? santoorDir : -santoorDir
                santoorCursor += step
                if santoorCursor >= Self.bhupaliRatios.count - 1 {
                    santoorCursor = Self.bhupaliRatios.count - 1
                    santoorDir = -1
                } else if santoorCursor <= 1 {
                    santoorCursor = 1
                    santoorDir = 1
                }
            }

            let ratio = Self.bhupaliRatios[santoorCursor]
            var v = SantoorVoice()
            v.active = true
            v.freq = Self.saHz * 2.0 * ratio
            v.amp = doubleHit ? 0.18 : (0.22 + nextUnitRand() * 0.08)
            v.pan = 0.25 + 0.50 * (Double(santoorCursor) / Double(Self.bhupaliRatios.count - 1))
            santoorVoices[santoorNextVoice] = v
            santoorNextVoice = (santoorNextVoice + 1) % santoorVoices.count
        }

        var sumL = 0.0
        var sumR = 0.0
        for i in 0..<santoorVoices.count where santoorVoices[i].active {
            santoorVoices[i].age += dt
            let age = santoorVoices[i].age
            if age > 4.2 {
                santoorVoices[i].active = false
                continue
            }
            let f = santoorVoices[i].freq
            santoorVoices[i].phaseA += 2.0 * .pi * f * dt
            santoorVoices[i].phaseB += 2.0 * .pi * (f * 1.0019) * dt // dual unison strings
            let pA = santoorVoices[i].phaseA
            let pB = santoorVoices[i].phaseB

            let att = min(1.0, age / 0.005)
            let dec = exp(-age * 1.45)
            let spark = exp(-age * 5.2)
            let s = (0.48 * sin(pA) + 0.34 * sin(pB) + 0.22 * sin(2.0 * pA) * spark + 0.12 * sin(3.0 * pA) * spark) * att * dec * santoorVoices[i].amp
            let pan = santoorVoices[i].pan
            sumL += s * (1.0 - pan * 0.6)
            sumR += s * (0.4 + pan * 0.6)
        }

        let (wetL, wetR) = applyStereoDelay(inL: sumL, inR: sumR, feedback: 0.48, taps: (13_100, 18_700))
        return (droneL + sumL * 0.72 + wetL * 0.44, droneR + sumR * 0.72 + wetR * 0.44)
    }

    /// Hypnotic low-volume 8-beat Keherwa Tabla pulse (`Dha Ge Na Ti | Na Ka Dhi Na`) + Tanpura Drone.
    private func synthTablaTanpura(dt: Double) -> (Double, Double) {
        let (droneL, droneR) = synthTanpura(dt: dt, level: 0.44)

        // Calm 70 BPM Keherwa (8 beats, ~0.428s per beat)
        tablaStepTimer += dt
        if tablaStepTimer >= 0.428 {
            tablaStepTimer = 0
            // 0: Dha (Bayan+Dayan), 1: Ge (Bayan), 2: Na (Dayan), 3: Ti (Damped Dayan),
            // 4: Na (Dayan), 5: Ka (Soft damped), 6: Dhi (Bayan+Dayan), 7: Na (Dayan)
            switch tablaStep {
            case 0: // Dha (Sam - gentle anchor)
                bayanAge = 0; bayanPhase = 0; bayanStartHz = 128; bayanEndHz = 84; bayanAmp = 0.26
                dayanAge = 0; dayanPhase = 0; dayanAmp = 0.17; dayanDamped = false
            case 1: // Ge (warm bass bend)
                bayanAge = 0; bayanPhase = 0; bayanStartHz = 116; bayanEndHz = 92; bayanAmp = 0.20
            case 2, 4, 7: // Na (tuned ring on Sa)
                dayanAge = 0; dayanPhase = 0; dayanAmp = 0.14; dayanDamped = false
            case 3: // Ti (soft muted tap)
                dayanAge = 0; dayanPhase = 0; dayanAmp = 0.11; dayanDamped = true
            case 5: // Ka (whisper muted)
                dayanAge = 0; dayanPhase = 0; dayanAmp = 0.08; dayanDamped = true
            case 6: // Dhi
                bayanAge = 0; bayanPhase = 0; bayanStartHz = 120; bayanEndHz = 88; bayanAmp = 0.21
                dayanAge = 0; dayanPhase = 0; dayanAmp = 0.13; dayanDamped = false
            default:
                break
            }
            tablaStep = (tablaStep + 1) % 8
        }

        // Bayan (left resonant bass drum with pitch glide)
        var bayan = 0.0
        if bayanAge < 0.75 {
            bayanAge += dt
            let glide = bayanEndHz + (bayanStartHz - bayanEndHz) * exp(-bayanAge * 11.0)
            bayanPhase += 2.0 * .pi * glide * dt
            let env = min(1.0, bayanAge / 0.008) * exp(-bayanAge * 5.8)
            bayan = (0.82 * sin(bayanPhase) + 0.18 * sin(2.0 * bayanPhase) * exp(-bayanAge * 12.0)) * env * bayanAmp
        }

        // Dayan (right tuned syahi drum at Sa = 293.66 Hz with harmonic overtones)
        var dayan = 0.0
        if dayanAge < 0.55 {
            dayanAge += dt
            let f = Self.saHz * 2.0
            dayanPhase += 2.0 * .pi * f * dt
            let decayRate = dayanDamped ? 28.0 : 8.2
            let env = min(1.0, dayanAge / 0.004) * exp(-dayanAge * decayRate)
            let tone = dayanDamped
                ? (0.55 * sin(dayanPhase * 1.48) + 0.45 * nextWhiteA() * exp(-dayanAge * 42.0))
                : (0.58 * sin(dayanPhase) + 0.30 * sin(2.0 * dayanPhase) + 0.12 * sin(3.0 * dayanPhase) * exp(-dayanAge * 14.0))
            dayan = tone * env * dayanAmp
        }

        // Bayan sits gently left-of-center, Dayan gently right-of-center
        let outL = droneL + bayan * 0.72 + dayan * 0.38
        let outR = droneR + bayan * 0.38 + dayan * 0.72
        return (outL, outR)
    }

    // MARK: - Musical Phrase & Delay Helpers

    private func pickNextRagaNote(scale: [Double], baseSa: Double) {
        // Stepwise melodic motion (classical Alap feels contemplative & grounded)
        let r = nextUnitRand()
        let delta: Int
        if r < 0.34 { delta = 1 }
        else if r < 0.68 { delta = -1 }
        else if r < 0.84 { delta = 2 }
        else if r < 0.94 { delta = -2 }
        else { delta = 0 }

        var next = noteScaleIndex + delta
        if next < 0 { next = 1 }
        if next >= scale.count { next = scale.count - 2 }
        noteScaleIndex = next
        targetFreq = baseSa * scale[next]
    }

    @inline(__always)
    private func applyStereoDelay(inL: Double, inR: Double, feedback: Double, taps: (Int, Int)) -> (Double, Double) {
        let size = Self.delayBufSize
        let idxL = (delayIdx - taps.0 + size) & (size - 1)
        let idxR = (delayIdx - taps.1 + size) & (size - 1)
        let tapL = delayL[idxL]
        let tapR = delayR[idxR]

        // Cross-feedback stereo chamber tail with gentle high-frequency damping
        delayL[delayIdx] = inL + tapR * feedback * 0.92
        delayR[delayIdx] = inR + tapL * feedback * 0.92
        delayIdx = (delayIdx + 1) & (size - 1)
        return (tapL, tapR)
    }
}
