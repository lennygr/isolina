import Foundation

/// Writes each sound of a pet in its voice: species calls, purrs and snores,
/// giggles, a little voice that speaks in syllables. Only parameters, no
/// recordings: the app and the CI previews render the same scores.
public enum PetSoundDesigner {
    /// `text` is what the little voice says (`babble`); the others ignore it.
    public static func score(_ cue: PetSoundCue, voice: PetVoice, text: String = "") -> SoundScore {
        var s = Sketch(voice, seed: voice.seed ^ SoundRandom.seed(cue.rawValue + text))
        switch cue {
        case .call: s.call()
        case .purr: s.purr()
        case .yawn: s.yawn()
        case .giggle: s.giggle()
        case .sneeze: s.sneeze()
        case .nom: s.nom()
        case .whistle: s.whistle()
        case .heart: s.heart()
        case .snort: s.snort(at: 0)
        case .babble: s.babble(text)
        }
        return SoundScore(notes: s.notes, level: level[cue] ?? 0.8)
    }

    /// Calls are the loudest; purrs and whistles stay soft.
    static let level: [PetSoundCue: Double] = [
        .call: 1, .purr: 0.55, .yawn: 0.75, .giggle: 0.8, .sneeze: 0.85, .nom: 0.75, .whistle: 0.6,
        .heart: 0.7, .snort: 0.8, .babble: 0.7,
    ]
}

/// A sound being written: notes in the pet's voice.
struct Sketch {
    let voice: PetVoice
    var random: SoundRandom
    var notes: [SoundNote] = []

    init(_ voice: PetVoice, seed: UInt64) {
        self.voice = voice
        random = SoundRandom(seed: seed)
    }

    var p: Double { voice.pitch }
    /// Durations follow the voice's speed.
    var pace: Double { 1 / voice.speed }

    /// Partials of a voiced sound, up to about 3.5 kHz: low voices buzz,
    /// high ones are nearly pure. `soft` rolls them off faster.
    func partials(_ pitch: Double, soft: Bool = false) -> [Double] {
        let count = max(1, min(16, Int(3500 / pitch)))
        return (1...count).map { pow(Double($0), soft ? -1.8 : -1.05) }
    }

    /// Centre of a vowel's resonance: brighter voices, brighter vowels; never
    /// below the pitch it colours.
    func formant(_ vowel: Character, over pitch: Double) -> Double {
        let f: Double = switch vowel {
        case "i": 2300
        case "e": 1800
        case "a": 1150
        case "o": 800
        case "u": 560
        case "m", "n": 330
        default: 1000
        }
        return max(f * (0.85 + 0.3 * voice.brightness), pitch * 1.6)
    }

    func formants(_ vowels: String, over pitch: Double) -> [Double] { vowels.map { formant($0, over: pitch) } }

    mutating func add(_ note: SoundNote) { notes.append(note) }

    /// A voiced syllable: pitch glide (multiples of the voice), vowels, breath.
    mutating func voiced(_ start: Double, _ duration: Double, _ pitch: [Double], vowels: String,
                         noise: Double = 0, noiseTone: Double = 2200, vibrato: Double = 0, vibratoRate: Double = 6,
                         flutter: Double = 0, flutterRate: Double = 25, attack: Double = 0.01, release: Double = 0.05,
                         soft: Bool = false, gain: Double = 1) {
        let hz = pitch.map { $0 * p }, mean = hz.reduce(0, +) / Double(hz.count)
        add(SoundNote(start: start, duration: duration, pitch: hz, harmonics: partials(mean, soft: soft),
                      vowel: vowels.isEmpty ? [] : formants(vowels, over: mean),
                      noise: min(noise + voice.breath * (soft ? 0.4 : 1), 0.95),
                      noiseTone: noiseTone, vibrato: vibrato, vibratoRate: vibratoRate, flutter: flutter,
                      flutterRate: flutterRate, attack: attack, release: release, gain: gain))
    }

    /// Breath alone: an "h", a "ciù", a puff of air.
    mutating func puff(_ start: Double, _ duration: Double, tone: Double, gain: Double = 1, attack: Double = 0.004,
                       release: Double = 0.04, flutter: Double = 0, flutterRate: Double = 30) {
        add(SoundNote(start: start, duration: duration, pitch: [100], harmonics: [0], noise: 1, noiseTone: tone,
                      flutter: flutter, flutterRate: flutterRate, attack: attack, release: release, gain: gain))
    }

    /// A clear tone at an absolute pitch (whistles, music box).
    mutating func tone(_ start: Double, _ duration: Double, _ hz: [Double], harmonics: [Double], ring: Bool = false,
                       noise: Double = 0, noiseTone: Double = 4000, vibrato: Double = 0, attack: Double = 0.01,
                       release: Double = 0.04, gain: Double = 1) {
        add(SoundNote(start: start, duration: duration, pitch: hz, harmonics: harmonics, noise: noise,
                      noiseTone: noiseTone, vibrato: vibrato, vibratoRate: 5.5, attack: attack, release: release,
                      ring: ring, gain: gain))
    }

    // MARK: Sounds

    /// The species' typical call.
    mutating func call() {
        let d = pace
        switch voice.species {
        case .cat:
            voiced(0, 0.46 * d, [0.92, 1.22, 1.16, 0.8], vowels: "miiaao", vibrato: 0.25, vibratoRate: 6.5,
                   attack: 0.03, release: 0.14)
        case .dog:
            if voice.snorty {
                voiced(0, 0.26 * d, [1.25, 1.0, 0.75], vowels: "uou", noise: 0.1, noiseTone: 900, attack: 0.01,
                       release: 0.08)
                snort(at: 0.36 * d)
            } else {
                let yappy = p > 330, bark = (yappy ? 0.13 : 0.17) * d, gap = (yappy ? 0.07 : 0.1) * d
                for i in 0..<2 {
                    let up = i == 0 ? 1.0 : 1.06
                    voiced(Double(i) * (bark + gap), bark, [1.35 * up, 1.1 * up, 0.82 * up], vowels: "uau",
                           noise: 0.1, noiseTone: 1800, attack: 0.006, release: 0.05)
                }
            }
        case .bunny:
            for i in 0..<2 {
                voiced(Double(i) * 0.12 * d, 0.07 * d, [1.1, 1.3, 1.15], vowels: "i", attack: 0.006, release: 0.03,
                       soft: true)
            }
            tone(0.3 * d, 0.1, [90, 55], harmonics: [1, 0.3], noise: 0.3, noiseTone: 400, attack: 0.002,
                 release: 0.08, gain: 0.8)
        case .hamster:
            for i in 0..<3 {
                voiced(Double(i) * 0.095 * d, 0.06 * d, [1, 1.35], vowels: "i", vibrato: 0.4, vibratoRate: 20,
                       attack: 0.005, release: 0.025, soft: true)
            }
        case .redPanda:
            for i in 0..<4 {
                voiced(Double(i) * 0.085 * d, 0.055 * d, [1.4, 0.95], vowels: "ie", noise: 0.08, attack: 0.004,
                       release: 0.025, soft: true, gain: i == 3 ? 0.8 : 1)
            }
        case .penguin:
            voiced(0, 0.32 * d, [0.95, 1.12, 1.0, 0.85], vowels: "oao", noise: 0.08, flutter: 0.25, flutterRate: 32,
                   attack: 0.02, release: 0.08)
            voiced(0.42 * d, 0.2 * d, [1.0, 1.15, 0.95], vowels: "oa", flutter: 0.25, flutterRate: 32, attack: 0.02,
                   release: 0.06, gain: 0.8)
        case .bear:
            voiced(0, 0.4 * d, [1.0, 1.08, 0.95], vowels: "ou", noise: 0.15, noiseTone: 700, flutter: 0.7,
                   flutterRate: 28, attack: 0.05, release: 0.1)
            voiced(0.46 * d, 0.3 * d, [1.1, 1.3, 1.15], vowels: "mm", attack: 0.03, release: 0.1, soft: true, gain: 0.8)
        case .frog:
            voiced(0, 0.09 * d, [1.3, 1.2], vowels: "i", flutter: 0.8, flutterRate: 45, attack: 0.005, release: 0.03)
            puff(0.12 * d, 0.015, tone: 3000, gain: 0.4)
            voiced(0.125 * d, 0.08 * d, [1.5, 1.25], vowels: "i", flutter: 0.6, flutterRate: 45, attack: 0.004,
                   release: 0.03)
        case .unicorn:
            voiced(0, 0.55 * d, [1.6, 1.4, 1.1, 0.9], vowels: "iea", noise: 0.06, vibrato: 1.2, vibratoRate: 14,
                   attack: 0.03, release: 0.15)
            sparkle(at: 0.5 * d, base: min(max(p * 3, 1600), 2600))
        case .dragon:
            voiced(0, 0.38 * d, [0.9, 1.3, 1.05], vowels: "ao", noise: 0.22, noiseTone: 1500, flutter: 0.35,
                   flutterRate: 30, attack: 0.02, release: 0.1)
            puff(0.42 * d, 0.14, tone: 3000, gain: 0.45, attack: 0.01, release: 0.1)
        case .ghost:
            voiced(0, 0.75 * d, [0.9, 1.1, 0.95, 0.8], vowels: "uou", noise: 0.3, vibrato: 0.6, vibratoRate: 5,
                   attack: 0.15, release: 0.3, soft: true)
        case .mochi:
            voiced(0, 0.12 * d, [1.15, 1.0], vowels: "oo", attack: 0.008, release: 0.04, soft: true)
            puff(0.17 * d, 0.04, tone: 5000, gain: 0.5)
            voiced(0.19 * d, 0.09 * d, [1.5, 1.35], vowels: "i", attack: 0.005, release: 0.04, soft: true)
        case .other:
            voiced(0, 0.08 * d, [1, 1.2], vowels: "i", attack: 0.006, release: 0.03, soft: true)
            voiced(0.14 * d, 0.1 * d, [1.1, 1.45], vowels: "i", attack: 0.006, release: 0.04, soft: true)
        }
    }

    /// Cats purr; the others snore, bulldogs louder.
    mutating func purr() {
        let d = pace
        if voice.species == .cat {
            for (i, (len, rate)) in [(0.55, 26.0), (0.7, 23.0)].enumerated() {
                let start = i == 0 ? 0 : 0.58 * d
                add(SoundNote(start: start, duration: len * d, pitch: [55], harmonics: [1, 0.6, 0.4, 0.3],
                              noise: 0.65, noiseTone: 450, flutter: 0.85, flutterRate: rate, attack: 0.2,
                              release: 0.3, gain: i == 0 ? 0.8 : 1))
            }
            return
        }
        let snore = voice.snorty ? 0.3 : 0.38
        voiced(0, (voice.snorty ? 0.85 : 0.7) * d, [snore, snore * 1.12], vowels: "oa", noise: voice.snorty ? 0.6 : 0.5,
               noiseTone: voice.snorty ? 500 : 700, flutter: voice.snorty ? 0.9 : 0.75,
               flutterRate: voice.snorty ? 22 : 30, attack: 0.25, release: 0.2)
        let exhale = (voice.snorty ? 1.0 : 0.85) * d
        if voice.snorty {
            voiced(exhale, 0.4 * d, [0.5, 0.45], vowels: "u", noise: 0.6, noiseTone: 900, flutter: 0.6, flutterRate: 35,
                   attack: 0.03, release: 0.15, gain: 0.7)
        }
        let whistle = min(max(p * 3.5, 900), 1900)
        tone(exhale + (voice.snorty ? 0.42 : 0) * d, 0.5 * d, [whistle, whistle * 0.85, whistle * 0.7],
             harmonics: [1, 0.06], noise: 0.25, noiseTone: 3000, attack: 0.08, release: 0.25,
             gain: voice.snorty ? 0.35 : 0.5)
    }

    mutating func yawn() {
        let d = pace
        voiced(0, 0.95 * d, [1.15, 1.35, 1.1, 0.8, 0.7], vowels: "aaoum", noise: 0.25, vibrato: 0.2, attack: 0.12,
               release: 0.25)
        voiced(0.98 * d, 0.18 * d, [0.9, 1.0], vowels: "m", attack: 0.03, release: 0.08, soft: true, gain: 0.5)
    }

    /// "Hi-hi-hi", a little lower each time.
    mutating func giggle() {
        let d = pace, step = [1.0, 0.94, 0.88, 0.84]
        for (i, s) in step.enumerated() {
            let t = Double(i) * 0.12 * d
            puff(t, 0.025, tone: 2500, gain: 0.25)
            voiced(t + 0.012, 0.075 * d, [1.6 * s, 1.45 * s], vowels: "i", noise: 0.15, attack: 0.006, release: 0.03)
        }
    }

    /// "Ah... ah... ciù!"
    mutating func sneeze() {
        let d = pace
        voiced(0, 0.18 * d, [1.05, 1.25], vowels: "a", noise: 0.3, attack: 0.05, release: 0.06, gain: 0.55)
        voiced(0.26 * d, 0.18 * d, [1.15, 1.45], vowels: "a", noise: 0.3, attack: 0.05, release: 0.06, gain: 0.7)
        let ciu = 0.54 * d
        puff(ciu, 0.07, tone: 6000, release: 0.04)
        voiced(ciu + 0.03, 0.12 * d, [1.9, 1.3], vowels: "iu", noise: 0.2, attack: 0.008, release: 0.06)
    }

    /// "Nom nom nom... mm!"
    mutating func nom() {
        let d = pace
        for (i, s) in [1.0, 1.06, 0.97].enumerated() {
            voiced(Double(i) * 0.2 * d, 0.14 * d, [1.12 * s, 1.0 * s, 0.95 * s], vowels: "nom", attack: 0.015,
                   release: 0.04)
        }
        voiced(0.62 * d, 0.22 * d, [1.05, 1.2, 1.1], vowels: "m", attack: 0.03, release: 0.08, soft: true, gain: 0.6)
    }

    /// A little pentatonic tune, whistled; each pet has its own.
    mutating func whistle() {
        let tunes: [[Double]] = [[0, 4, 7, 12, 7], [7, 4, 0, 4, 12], [0, 2, 4, 7, 4, 12], [12, 9, 7, 4, 7]]
        let tune = tunes[Int(voice.seed % UInt64(tunes.count))]
        let base = min(max(1300 * pow(p / 500, 0.25), 900), 2200), step = 0.12 * pace
        var previous = tune[0]
        for (i, semitones) in tune.enumerated() {
            let last = i == tune.count - 1
            let from = base * pow(2, previous / 12), to = base * pow(2, semitones / 12)
            tone(Double(i) * step, (last ? 2.2 : 1.1) * step, [from, to, to], harmonics: [1, 0.04], noise: 0.1,
                 vibrato: last ? 0.25 : 0.1, attack: 0.02, release: last ? 0.08 : 0.03, gain: last ? 0.9 : 1)
            previous = semitones
        }
    }

    /// A music-box arpeggio and a soft "aww".
    mutating func heart() {
        let base = min(max(p * 2, 700), 1500)
        for (i, semitones) in [0.0, 4, 7, 12].enumerated() {
            tone(Double(i) * 0.09 * pace, 0.5, [base * pow(2, semitones / 12)], harmonics: [1, 0.15, 0.05], ring: true,
                 attack: 0.004, release: 0.1, gain: 0.8)
        }
        voiced(0.15 * pace, 0.45 * pace, [1.25, 1.05, 0.9], vowels: "aou", attack: 0.06, release: 0.18, soft: true,
               gain: 0.45)
    }

    /// Two snorts and a puff ("hnk-hnk, pff").
    mutating func snort(at start: Double) {
        let d = pace
        for i in 0..<2 {
            voiced(start + Double(i) * 0.17 * d, 0.1 * d, [0.55, 0.5], vowels: "n", noise: 0.4, noiseTone: 700,
                   flutter: 0.7, flutterRate: 38, attack: 0.005, release: 0.04)
        }
        puff(start + 0.36 * d, 0.16, tone: 1500, gain: 0.4, attack: 0.01, release: 0.1)
    }

    /// A little sparkle of bells (the unicorn's call).
    mutating func sparkle(at start: Double, base: Double) {
        for (i, k) in [1.0, 1.5, 2.0].enumerated() {
            tone(start + Double(i) * 0.05, 0.3, [base * k], harmonics: [1, 0.1], ring: true, attack: 0.003,
                 release: 0.08, gain: 0.35)
        }
    }

    // MARK: Little voice

    /// Speaks `text` in syllables, Animal Crossing style: a blip for each
    /// syllable, coloured by its vowel and started by its consonant.
    mutating func babble(_ text: String) {
        var syllables = Self.syllables(text)
        if !syllables.contains(where: { $0 != nil }) { syllables = defaultWords() }
        let unit = 0.085 * pace, question = text.contains("?"), shout = text.contains("!")
        let voicedCount = syllables.compactMap { $0 }.count
        var t = 0.0, drift = 0.0, spoken = 0
        for syllable in syllables {
            guard let (onset, vowel) = syllable else {
                t += unit * 0.8
                continue
            }
            guard t < 2.2 else { break }
            spoken += 1
            drift = min(max(drift + random.between(-1.2, 1.2), -2.5), 2.5)
            var semitones = drift + (Self.vowelStep[vowel] ?? 0) + (shout ? 2 : 0)
            if question, spoken == voicedCount { semitones += 4 }
            let f = 1.25 * pow(2, semitones / 12)
            var start = t, vowels = String(vowel)
            switch Self.kind(onset) {
            case .plosive:
                puff(t, 0.012, tone: 3000, gain: 0.5, attack: 0.002, release: 0.008)
                start += 0.008
            case .fricative(let tone):
                puff(t, 0.03, tone: tone, gain: 0.35, attack: 0.005, release: 0.015)
                start += 0.02
            case .nasal:
                vowels = "m" + vowels
            case .none:
                break
            }
            voiced(start, unit * 0.85, [f * 1.04, f], vowels: vowels, attack: 0.006, release: 0.03,
                   gain: shout ? 1 : 0.9)
            t += unit
        }
    }

    enum Onset { case none, plosive, fricative(Double), nasal }

    static func kind(_ c: Character?) -> Onset {
        guard let c else { return .none }
        switch c {
        case "p", "b", "t", "d", "k", "g", "c", "q": return .plosive
        case "s", "z", "x": return .fricative(5000)
        case "f", "v", "h", "j": return .fricative(2500)
        case "m", "n", "l", "r", "w", "y": return .nasal
        default: return .none
        }
    }

    static let vowelStep: [Character: Double] = ["i": 2, "e": 1, "a": 0, "o": -1, "u": -2]

    /// (consonant before the vowel, vowel); nil is the pause between words.
    static func syllables(_ text: String) -> [(Character?, Character)?] {
        let plain = text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        var out: [(Character?, Character)?] = [], onset: Character?
        for c in plain {
            if "aeiou".contains(c) {
                out.append((onset, c))
                onset = nil
            } else if c.isLetter, c.isASCII {
                onset = c
            } else if c == " " || c.isPunctuation, let last = out.last, last != nil {
                out.append(nil)
                onset = nil
            }
        }
        while let last = out.last, last == nil { out.removeLast() }
        return out
    }

    /// When there is nothing to say: a few syllables of its own.
    mutating func defaultWords() -> [(Character?, Character)?] {
        let onsets: [Character] = ["p", "m", "b", "n", "t"], vowels: [Character] = ["a", "i", "o", "u", "e"]
        return (0..<4).map { i in
            i == 2 ? nil : (onsets[Int(random.next() % 5)], vowels[Int(random.next() % 5)])
        }
    }
}
