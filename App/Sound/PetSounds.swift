import ActivityKit
import Foundation
import PetCore

/// The pets' sounds in the app: each in the pet's own voice (`PetVoice`),
/// rendered when needed and kept for a while.
@MainActor
enum PetSounds {
    static var enabled: Bool { UserDefaults.standard.object(forKey: AppSettings.Key.sounds) as? Bool ?? true }
    static var volume: Float { Float(UserDefaults.standard.object(forKey: AppSettings.Key.soundVolume) as? Double ?? 0.8) }

    /// `text` is what the little voice says (`babble`).
    static func play(_ cue: PetSoundCue, for pet: PetLibrary.Entry, text: String = "", exclusive: Bool = true) {
        guard enabled else { return }
        PetSoundPlayer.shared.play(samples(cue, voice: pet.voice, text: text), volume: volume, exclusive: exclusive)
    }

    /// Cuddles take turns: a heart, the call, a giggle, a snort (or a sneeze).
    static func cuddle(_ taps: Int, pet: PetLibrary.Entry) {
        let snort: PetSoundCue = pet.voice.snorty ? .snort : .sneeze
        play([.heart, .call, .giggle, snort][taps % 4], for: pet)
    }

    /// Now and then while the pet wanders around the island.
    static func wander(_ pet: PetLibrary.Entry) {
        var cues: [PetSoundCue] = [.call, .giggle, .whistle, .sneeze, .nom, .yawn]
        if pet.voice.snorty { cues.append(.snort) }
        play(cues.randomElement() ?? .call, for: pet, exclusive: false)
    }

    private static var cache: [String: [Float]] = [:]
    private static var order: [String] = []

    private static func samples(_ cue: PetSoundCue, voice: PetVoice, text: String) -> [Float] {
        let key = "\(voice.seed)|\(voice.pitch)|\(cue.rawValue)|\(text)"
        if let hit = cache[key] { return hit }
        let score = PetSoundDesigner.score(cue, voice: voice, text: text)
        let samples = PetSynth.render(score, sampleRate: PetSoundPlayer.sampleRate, seed: voice.seed)
        cache[key] = samples
        order.append(key)
        if order.count > 12 { cache[order.removeFirst()] = nil }
        return samples
    }
}

/// Sound files for what plays with the app closed: notifications and Live
/// Activity alerts can only play files, from `Library/Sounds`. CAF IMA4 at
/// 16 kHz, a few KB each, named after the voice: a new voice writes new ones.
enum PetSoundFiles {
    static var folder: URL {
        URL.libraryDirectory.appending(path: "Sounds", directoryHint: .isDirectory)
    }

    static func name(_ cue: PetSoundCue, voice: PetVoice) -> String {
        let key = "\(voice.seed)|\(voice.pitch)|\(voice.speed)|\(voice.snorty)|v1"
        return "isolina-\(cue.rawValue)-\(String(SoundRandom.seed(key), radix: 36)).caf"
    }

    /// The file's name, written if missing; nil if it cannot be written.
    static func ensure(_ cue: PetSoundCue, voice: PetVoice) -> String? {
        let name = name(cue, voice: voice), url = folder.appending(path: name)
        if FileManager.default.fileExists(atPath: url.path) { return name }
        let score = PetSoundDesigner.score(cue, voice: voice)
        let samples = PetSynth.render(score, sampleRate: SoundFile.notificationRate, seed: voice.seed)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try SoundFile.caf(samples, sampleRate: SoundFile.notificationRate).write(to: url, options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    /// Removes our old files (other voices); keeps `names`.
    static func prune(keeping names: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files where file.hasPrefix("isolina-") && file.hasSuffix(".caf") && !names.contains(file) {
            try? FileManager.default.removeItem(at: folder.appending(path: file))
        }
    }

    /// Live Activity alerts: the pet's call when "Pet's voice in island alerts"
    /// is on, otherwise the chime. Also for the alerts of future activities.
    static func alertSound(_ cue: PetSoundCue = .call, pet: PetLibrary.Entry,
                           settings: AppSettings) -> AlertConfiguration.AlertSound {
        guard settings.voiceAlerts, let name = ensure(cue, voice: pet.voice) else { return .named("isolina-plin.wav") }
        return .named(name)
    }
}
