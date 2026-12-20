import Foundation
import PetCore

/// Every pet's sounds as WAV files, rendered by the same synthesiser as the
/// app: CI turns them into .m4a to listen to anywhere, and checks the
/// notification files (CAF IMA4) with Apple's own decoder.
///   swift run PetPreviews --sounds build/sound-wav
enum SoundPreviews {
    static var pets: [(id: String, name: String, voice: PetVoice)] {
        [(BuiltInPets.nuvola.id, BuiltInPets.nuvola.name, PetVoice(species: .cat, recipe: nil, id: BuiltInPets.nuvola.id))]
            + StarterPets.recipes.map { ($0.id, $0.recipe.name, PetVoice(species: $0.recipe.species, recipe: $0.recipe, id: $0.id)) }
            + HouseDogs.all.map { ($0.id, $0.recipe.name, PetVoice(species: $0.recipe.species, recipe: $0.recipe, id: $0.id)) }
    }

    static let rate = 44_100

    static func write(to dir: URL) {
        let each = dir.appending(path: "each"), caf = dir.appending(path: "caf")
        for folder in [dir, each, caf] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        var index = ["id\tname\tpitch\tspeed\tsnorty\tcues"]
        for pet in pets {
            let cues = PetSoundCue.cues(for: pet.voice)
            var all: [Float] = []
            for cue in cues {
                let text = "Ciao! Sono \(pet.name), che bella giornata!"
                let score = PetSoundDesigner.score(cue, voice: pet.voice, text: text)
                let samples = PetSynth.render(score, sampleRate: Double(rate), seed: pet.voice.seed)
                save(SoundFile.wav(samples, sampleRate: rate), each.appending(path: "\(pet.id)-\(cue.rawValue).wav"))
                all += samples + [Float](repeating: 0, count: rate * 45 / 100)
            }
            save(SoundFile.wav(all, sampleRate: rate), dir.appending(path: "\(pet.id).wav"))
            // What notifications and Live Activity alerts play, and the same at 16 kHz in WAV to compare.
            let call = PetSynth.render(PetSoundDesigner.score(.call, voice: pet.voice),
                                       sampleRate: SoundFile.notificationRate, seed: pet.voice.seed)
            save(SoundFile.caf(call, sampleRate: SoundFile.notificationRate), caf.appending(path: "\(pet.id)-call.caf"))
            save(SoundFile.wav(call, sampleRate: Int(SoundFile.notificationRate)), caf.appending(path: "\(pet.id)-call.wav"))
            index.append([pet.id, pet.name, String(format: "%.0f", pet.voice.pitch), String(format: "%.2f", pet.voice.speed),
                          pet.voice.snorty ? "yes" : "no", cues.map(\.rawValue).joined(separator: " ")].joined(separator: "\t"))
            print("sounds: \(pet.id) \(cues.count)")
        }
        save(Data((index.joined(separator: "\n") + "\n").utf8), dir.appending(path: "index.tsv"))
    }

    static func save(_ data: Data, _ url: URL) {
        do { try data.write(to: url) } catch { print("::warning::could not write \(url.path): \(error)") }
    }
}
