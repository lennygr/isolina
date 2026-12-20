import AVFAudio
import CoreAudio
import Foundation
import Synchronization

/// Plays the pets' sounds while the app is open: samples rendered on the spot
/// by `PetSynth`, mixed by one AVAudioSourceNode. Ambient session: sounds
/// follow the silent switch and never stop the user's music. The engine
/// pauses after a few quiet seconds and restarts at the next sound (also
/// after a call or a change of headphones has stopped it).
@MainActor
final class PetSoundPlayer {
    static let shared = PetSoundPlayer()
    static let sampleRate = 44_100.0

    private let engine = AVAudioEngine()
    private let mixer = SoundMixer()
    private var ready = false
    private var idle: Task<Void, Never>?

    /// `exclusive` fades out whatever is playing first.
    func play(_ samples: [Float], volume: Float, exclusive: Bool) {
        guard !samples.isEmpty, prepare() else { return }
        engine.mainMixerNode.outputVolume = volume
        mixer.add(samples, exclusive: exclusive)
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        idle?.cancel()
        let seconds = Double(samples.count) / Self.sampleRate + 3
        idle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.mixer.isQuiet else { return }
            self.engine.pause()
            self.mixer.prune()
        }
    }

    private func prepare() -> Bool {
        if ready { return true }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        // No audio output (some simulators): no sounds rather than an engine that cannot run.
        let output = engine.outputNode.outputFormat(forBus: 0)
        guard output.sampleRate > 0, output.channelCount > 0 else { return false }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1) else { return false }
        let source = Self.makeSource(mixer, format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.prepare()
        ready = true
        return true
    }

    /// Made outside the main actor: the audio thread calls the block.
    private nonisolated static func makeSource(_ mixer: SoundMixer, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { isSilence, _, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return 0 }
            let frames = Int(frameCount)
            if !mixer.render(into: out, frames: frames) { isSilence.pointee = true }
            // Mono: any other channel gets the same.
            for buffer in buffers.dropFirst() { buffer.mData?.copyMemory(from: out, byteCount: frames * 4) }
            return 0
        }
    }
}

/// The sounds being heard, shared with the audio thread: it only reads the
/// samples and moves forward; adding and tidying up (which frees memory)
/// happen on the main thread.
final class SoundMixer: Sendable {
    struct Voice {
        var samples: [Float]
        var position = 0
        /// Fading out: samples left.
        var fade: Int?
        var done: Bool { position >= samples.count || fade == 0 }
    }

    static let fadeLength = 512
    /// At most this many at once: the oldest fades out.
    static let polyphony = 3
    private let voices = Mutex<[Voice]>([])

    func add(_ samples: [Float], exclusive: Bool) {
        voices.withLock { voices in
            voices.removeAll { $0.done }
            for i in voices.indices where exclusive || i <= voices.count - Self.polyphony {
                voices[i].fade = min(voices[i].fade ?? Self.fadeLength, Self.fadeLength)
            }
            voices.append(Voice(samples: samples))
        }
    }

    var isQuiet: Bool { voices.withLock { $0.allSatisfy(\.done) } }

    func prune() { voices.withLock { $0.removeAll { $0.done } } }

    /// Audio thread: mixes the voices into `out`; false when all were silent.
    func render(into out: UnsafeMutablePointer<Float>, frames: Int) -> Bool {
        out.update(repeating: 0, count: frames)
        return voices.withLock { voices in
            var playing = false
            for i in voices.indices where !voices[i].done {
                playing = true
                let start = voices[i].position, fade = voices[i].fade
                let count = min(frames, voices[i].samples.count - start, fade ?? .max)
                voices[i].samples.withUnsafeBufferPointer { samples in
                    for k in 0..<count {
                        let gain = fade.map { Float($0 - k) / Float(Self.fadeLength) } ?? 1
                        out[k] += samples[start + k] * gain
                    }
                }
                voices[i].position += count
                if let fade { voices[i].fade = fade - count }
            }
            for k in 0..<frames { out[k] = min(max(out[k], -1), 1) }
            return playing
        }
    }
}
