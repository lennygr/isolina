import Foundation

/// One sound event: a voiced tone (harmonics, an optional vowel resonance)
/// mixed with breath noise, shaped by an envelope. Pitch and vowel follow
/// breakpoints spread evenly over the note.
public struct SoundNote: Hashable, Sendable {
    public var start: Double
    public var duration: Double
    /// Hz, glided from one breakpoint to the next.
    public var pitch: [Double]
    /// Amplitudes of the partials: [1] is a pure sine.
    public var harmonics: [Double] = [1]
    /// Centre of the vowel resonance (Hz breakpoints); empty: none.
    public var vowel: [Double] = []
    /// Share of breath noise, 0...1, and how bright it is (lowpass, Hz).
    public var noise: Double = 0
    public var noiseTone: Double = 2000
    /// Pitch wobble in semitones, and its rate.
    public var vibrato: Double = 0
    public var vibratoRate: Double = 6
    /// Amplitude pulses (purr, growl, croak), 0...1, and their rate.
    public var flutter: Double = 0
    public var flutterRate: Double = 25
    public var attack: Double = 0.01
    public var release: Double = 0.05
    /// Fades away like a bell instead of holding.
    public var ring = false
    public var gain: Double = 1

    public init(start: Double, duration: Double, pitch: [Double], harmonics: [Double] = [1], vowel: [Double] = [],
                noise: Double = 0, noiseTone: Double = 2000, vibrato: Double = 0, vibratoRate: Double = 6,
                flutter: Double = 0, flutterRate: Double = 25, attack: Double = 0.01, release: Double = 0.05,
                ring: Bool = false, gain: Double = 1) {
        self.start = start
        self.duration = duration
        self.pitch = pitch
        self.harmonics = harmonics
        self.vowel = vowel
        self.noise = noise
        self.noiseTone = noiseTone
        self.vibrato = vibrato
        self.vibratoRate = vibratoRate
        self.flutter = flutter
        self.flutterRate = flutterRate
        self.attack = attack
        self.release = release
        self.ring = ring
        self.gain = gain
    }
}

/// A short sound: notes that may overlap, and how loud it is next to the others.
public struct SoundScore: Hashable, Sendable {
    public var notes: [SoundNote]
    /// Peak level, 0...1 (purrs are softer than barks).
    public var level: Double

    public init(notes: [SoundNote], level: Double = 1) {
        self.notes = notes
        self.level = level
    }

    public var duration: Double { notes.map { $0.start + $0.duration }.max() ?? 0 }
}

/// Renders scores into samples: no recorded audio, only parameters.
public enum PetSynth {
    /// Loudest sample of a score at level 1.
    public static let peak = 0.85

    /// Mono samples in -1...1 at `sampleRate`, the same for the same input.
    public static func render(_ score: SoundScore, sampleRate: Double, seed: UInt64 = 1) -> [Float] {
        let total = Int((score.duration + 0.01) * sampleRate)
        guard total > 0, sampleRate > 0 else { return [] }
        var out = [Double](repeating: 0, count: total)
        var random = SoundRandom(seed: seed)
        for note in score.notes { add(note, to: &out, sampleRate: sampleRate, random: &random) }
        let loudest = out.reduce(0) { max($0, abs($1)) }
        let scale = loudest > 0 ? peak * min(max(score.level, 0), 1) / loudest : 0
        return out.map { Float($0 * scale) }
    }

    static func add(_ n: SoundNote, to out: inout [Double], sampleRate sr: Double, random: inout SoundRandom) {
        let first = Int(n.start * sr), count = Int(n.duration * sr)
        guard count > 1, !n.pitch.isEmpty else { return }
        let nyquist = sr * 0.45
        // The tone at RMS 0.5 whatever its partials; breath at RMS 0.35.
        let rms = sqrt(n.harmonics.reduce(0) { $0 + $1 * $1 } / 2)
        let a = 1 - exp(-2 * Double.pi * min(n.noiseTone, nyquist) / sr), b = 1 - a
        // Two one-pole low-passes (12 dB per octave) of uniform noise (variance 1/3).
        let noiseScale = 0.35 / sqrt(pow(a, 4) * (1 + b * b) / pow(1 - b * b, 3) / 3)
        var phase = 0.0, low1 = 0.0, low2 = 0.0
        var resonance = Biquad()
        for i in 0..<count {
            let index = first + i
            guard index >= 0 else { continue }
            guard index < out.count else { break }
            let t = Double(i) / sr, u = Double(i) / Double(count - 1)
            var f = interpolate(n.pitch, u)
            if n.vibrato != 0 { f *= pow(2, n.vibrato / 12 * sin(2 * .pi * n.vibratoRate * t)) }
            phase += 2 * .pi * f / sr
            if phase > 2000 * .pi { phase -= 2000 * .pi }
            var tone = 0.0
            for (k, h) in n.harmonics.enumerated() where h != 0 {
                if f * Double(k + 1) > nyquist { break }
                tone += h * sin(phase * Double(k + 1))
            }
            if rms > 0 { tone *= 0.5 / rms }
            if !n.vowel.isEmpty {
                if i % 16 == 0 { resonance.bandpass(min(interpolate(n.vowel, u), nyquist), q: 3.5, sampleRate: sr) }
                tone = 0.45 * tone + 1.3 * resonance.process(tone)
            }
            var sample = tone
            if n.noise > 0 {
                low1 += a * (random.signed() - low1)
                low2 += a * (low1 - low2)
                sample = tone * (1 - n.noise) + low2 * noiseScale * n.noise
            }
            var level = envelope(t, n)
            if n.flutter > 0 { level *= 1 - n.flutter * (0.5 + 0.5 * sin(2 * .pi * n.flutterRate * t)) }
            out[index] += n.gain * level * sample
        }
    }

    static func envelope(_ t: Double, _ n: SoundNote) -> Double {
        let a = n.attack > 0 ? min(1, t / n.attack) : 1
        let r = n.release > 0 ? min(1, max(0, (n.duration - t) / n.release)) : 1
        let e = smooth(a) * smooth(r)
        return n.ring ? e * exp(-4.5 * t / n.duration) : e
    }

    static func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    /// The value at `u` (0...1) of breakpoints spread evenly, glided on a
    /// log scale (pitches, resonances).
    static func interpolate(_ v: [Double], _ u: Double) -> Double {
        guard v.count > 1 else { return v.first ?? 0 }
        let x = min(max(u, 0), 1) * Double(v.count - 1)
        let i = min(Int(x), v.count - 2)
        let s = smooth(x - Double(i))
        guard v[i] > 0, v[i + 1] > 0 else { return v[i] + (v[i + 1] - v[i]) * s }
        return v[i] * pow(v[i + 1] / v[i], s)
    }
}

/// A band-pass filter (RBJ cookbook, 0 dB peak): the vowel of a voice.
struct Biquad {
    var b0 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    mutating func bandpass(_ f: Double, q: Double, sampleRate: Double) {
        let w = 2 * Double.pi * f / sampleRate, alpha = sin(w) / (2 * q), a0 = 1 + alpha
        b0 = alpha / a0
        b2 = -alpha / a0
        a1 = -2 * cos(w) / a0
        a2 = (1 - alpha) / a0
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1
        x1 = x
        y2 = y1
        y1 = y
        return y
    }
}

/// A small deterministic random generator (xorshift*): the same pet always
/// makes the same sounds.
public struct SoundRandom: RandomNumberGenerator, Sendable {
    var state: UInt64

    public init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }

    public mutating func next() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 2_685_821_657_736_338_717
    }

    /// 0..<1.
    public mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }

    mutating func signed() -> Double { unit() * 2 - 1 }

    public mutating func between(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }

    /// FNV-1a: a stable seed from text (the pet's id, a phrase).
    public static func seed(_ text: String) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for b in text.utf8 {
            h ^= UInt64(b)
            h = h &* 0x100_0000_01B3
        }
        return h
    }
}
