import AVFoundation
import os

/// Polyphonic additive-sine synth with simple ADSR envelopes.
///
/// `noteOn(midi:)` / `noteOff(midi:)` are safe to call from the main thread.
/// The audio render block reads voice state behind an unfair lock; it takes
/// the lock briefly and only writes envelope/phase state.
final class PianoSynth {

    // MARK: - Tunables

    private let voiceCount = 16
    private let attack: Double = 0.005
    private let decay: Double = 0.20
    private let sustain: Double = 0.50
    private let release: Double = 0.30
    /// Master gain applied after voice summing. Tuned to avoid clipping with
    /// several simultaneous voices.
    private let masterGain: Float = 0.18

    // MARK: - Voice model

    private struct Voice {
        enum Stage { case idle, attack, decay, sustain, release }
        var stage: Stage = .idle
        var midi: Int = 0
        var freq: Double = 0
        var phase: Double = 0
        var env: Double = 0
        /// Monotonically increasing tick used for voice stealing.
        var startedAt: UInt64 = 0
    }

    private let lock = OSAllocatedUnfairLock(initialState: [Voice](repeating: Voice(), count: 16))
    private var tickCounter: UInt64 = 0

    // MARK: - Audio graph

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode!
    private var sampleRate: Double = 44100

    init() {
        let outputFormat = engine.outputNode.inputFormat(forBus: 0)
        sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 44100

        // Stereo float format matching the hardware output.
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 2,
            interleaved: false
        )!

        let source = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self = self else { return noErr }
            return self.render(frameCount: Int(frameCount), abl: audioBufferList)
        }
        sourceNode = source

        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
    }

    // MARK: - Public

    func start() {
        configureAudioSession()
        do {
            try engine.start()
        } catch {
            print("PianoSynth engine start failed: \(error)")
        }
    }

    func noteOn(midi: Int) {
        let freq = MusicTheory.frequency(midi: midi)
        lock.withLock { voices in
            tickCounter &+= 1
            let now = tickCounter
            // Reuse an existing voice for the same note (re-trigger).
            if let i = voices.firstIndex(where: { $0.midi == midi && $0.stage != .idle }) {
                voices[i].stage = .attack
                voices[i].startedAt = now
                return
            }
            // Find idle voice, otherwise steal the oldest.
            if let i = voices.firstIndex(where: { $0.stage == .idle }) {
                voices[i] = Voice(stage: .attack, midi: midi, freq: freq, phase: 0, env: 0, startedAt: now)
            } else if let i = voices.indices.min(by: { voices[$0].startedAt < voices[$1].startedAt }) {
                voices[i] = Voice(stage: .attack, midi: midi, freq: freq, phase: 0, env: 0, startedAt: now)
            }
        }
    }

    func noteOff(midi: Int) {
        lock.withLock { voices in
            for i in voices.indices where voices[i].midi == midi && voices[i].stage != .idle && voices[i].stage != .release {
                voices[i].stage = .release
            }
        }
    }

    /// Force-release every voice — useful when the user switches instruments
    /// and a stuck note would otherwise keep ringing in the old transposition.
    func allNotesOff() {
        lock.withLock { voices in
            for i in voices.indices where voices[i].stage != .idle {
                voices[i].stage = .release
            }
        }
    }

    // MARK: - Render

    private func render(frameCount: Int, abl: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        let sr = sampleRate
        let attackInc = 1.0 / (attack * sr)
        let decayDelta = (1.0 - sustain) / (decay * sr)
        let releaseDelta = sustain / (release * sr)

        // Take a local snapshot of voices, render, then write back.
        var voicesSnapshot = lock.withLock { $0 }

        // Clear output.
        for b in 0..<buffers.count {
            let ptr = buffers[b].mData!.assumingMemoryBound(to: Float.self)
            for i in 0..<frameCount { ptr[i] = 0 }
        }

        let leftPtr = buffers[0].mData!.assumingMemoryBound(to: Float.self)
        let rightPtr = buffers.count > 1 ? buffers[1].mData!.assumingMemoryBound(to: Float.self) : leftPtr

        for vi in voicesSnapshot.indices {
            if voicesSnapshot[vi].stage == .idle { continue }
            let twoPiOverSr = 2.0 * .pi / sr
            for frame in 0..<frameCount {
                // Envelope advance.
                switch voicesSnapshot[vi].stage {
                case .attack:
                    voicesSnapshot[vi].env += attackInc
                    if voicesSnapshot[vi].env >= 1.0 {
                        voicesSnapshot[vi].env = 1.0
                        voicesSnapshot[vi].stage = .decay
                    }
                case .decay:
                    voicesSnapshot[vi].env -= decayDelta
                    if voicesSnapshot[vi].env <= sustain {
                        voicesSnapshot[vi].env = sustain
                        voicesSnapshot[vi].stage = .sustain
                    }
                case .sustain:
                    break
                case .release:
                    voicesSnapshot[vi].env -= releaseDelta
                    if voicesSnapshot[vi].env <= 0 {
                        voicesSnapshot[vi].env = 0
                        voicesSnapshot[vi].stage = .idle
                    }
                case .idle:
                    break
                }

                if voicesSnapshot[vi].stage == .idle { break }

                let phase = voicesSnapshot[vi].phase
                // Additive: fundamental + 2nd harmonic + 3rd harmonic, mildly weighted.
                let sample = sin(phase) + 0.35 * sin(2 * phase) + 0.18 * sin(3 * phase)
                let amp = Float(voicesSnapshot[vi].env * sample) * masterGain
                leftPtr[frame] += amp
                rightPtr[frame] += amp

                voicesSnapshot[vi].phase += twoPiOverSr * voicesSnapshot[vi].freq
                if voicesSnapshot[vi].phase > 2 * .pi {
                    voicesSnapshot[vi].phase -= 2 * .pi
                }
            }
        }

        // Soft clip to keep things sane if a lot of voices stack.
        for frame in 0..<frameCount {
            leftPtr[frame] = softClip(leftPtr[frame])
            if rightPtr != leftPtr { rightPtr[frame] = softClip(rightPtr[frame]) }
        }

        let finalVoices = voicesSnapshot
        lock.withLock { $0 = finalVoices }
        return noErr
    }

    @inline(__always)
    private func softClip(_ x: Float) -> Float {
        // Tanh-like soft clip approximation.
        let y = max(-1.5, min(1.5, x))
        return y - (y * y * y) / 3.0
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            print("PianoSynth audio session config failed: \(error)")
        }
    }
}
