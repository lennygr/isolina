import Foundation
import Testing
@testable import PetCore

/// Phase 4: every pet has its own synthesised voice and sounds.
@Suite("Pet sounds")
struct PetSoundTests {
    /// Built-in pets, Achille and Leo.
    static var voices: [(id: String, voice: PetVoice)] {
        [("nuvola", PetVoice(species: .cat, recipe: nil, id: "nuvola"))]
            + StarterPets.recipes.map { ($0.id, PetVoice(species: $0.recipe.species, recipe: $0.recipe, id: $0.id)) }
            + HouseDogs.all.map { ($0.id, PetVoice(species: $0.recipe.species, recipe: $0.recipe, id: $0.id)) }
    }

    static func voice(_ id: String) -> PetVoice { voices.first { $0.id == id }!.voice }

    @Test func everyPetHasItsSounds() {
        for (id, voice) in Self.voices {
            let cues = PetSoundCue.cues(for: voice)
            #expect((6...10).contains(cues.count), "\(id)")
            for cue in cues {
                let score = PetSoundDesigner.score(cue, voice: voice, text: "Ciao, che bella giornata!")
                let samples = PetSynth.render(score, sampleRate: 22_050, seed: voice.seed)
                let peak = samples.reduce(0) { max($0, abs($1)) }
                #expect(!samples.isEmpty && samples.allSatisfy(\.isFinite), "\(id) \(cue)")
                #expect(peak > 0.2 && peak <= 0.86, "\(id) \(cue): \(peak)")
                #expect(score.duration < 2.5, "\(id) \(cue): \(score.duration) s")
            }
        }
    }

    @Test func renderingIsDeterministic() {
        let voice = Self.voice("custom-leo")
        let score = PetSoundDesigner.score(.call, voice: voice)
        #expect(PetSynth.render(score, sampleRate: 16_000, seed: 3) == PetSynth.render(score, sampleRate: 16_000, seed: 3))
        #expect(PetSoundDesigner.score(.babble, voice: voice, text: "Ciao") == PetSoundDesigner.score(.babble, voice: voice, text: "Ciao"))
    }

    @Test func achilleIsLowAndSnortyLeoIsHigher() {
        let achille = Self.voice("custom-achille"), leo = Self.voice("custom-leo")
        #expect(achille.pitch < 230 && leo.pitch > 340)
        #expect(achille.pitch * 1.5 < leo.pitch)
        #expect(achille.snorty && !leo.snorty)
        #expect(PetSoundCue.cues(for: achille).contains(.snort))
        #expect(!PetSoundCue.cues(for: leo).contains(.snort))
        // Achille snores slower and lower: his snore is longer.
        #expect(PetSoundDesigner.score(.purr, voice: achille).duration > PetSoundDesigner.score(.purr, voice: leo).duration)
    }

    @Test func everyPetSoundsDifferent() {
        let voices = Self.voices.map(\.voice)
        #expect(Set(voices.map(\.pitch)).count == voices.count)
        let created = PetVoice(species: .cat, recipe: PetRecipe(name: "Bea", species: .cat), id: "custom-1")
        let other = PetVoice(species: .cat, recipe: PetRecipe(name: "Bea", species: .cat), id: "custom-2")
        #expect(created.pitch != other.pitch)
        #expect(PetSoundDesigner.score(.call, voice: created) != PetSoundDesigner.score(.call, voice: other))
    }

    @Test func babbleFollowsTheText() {
        let voice = Self.voice("miele")
        let short = PetSoundDesigner.score(.babble, voice: voice, text: "Ciao!")
        let long = PetSoundDesigner.score(.babble, voice: voice, text: "Oggi mangiamo una torta di mele")
        #expect(long.duration > short.duration * 2)
        #expect(PetSoundDesigner.score(.babble, voice: voice, text: "🐾").duration > 0.2)
        let syllables = Sketch.syllables("Ciao, mondo")
        #expect(String(syllables.compactMap { $0?.1 }) == "iaooo")
        #expect(syllables.filter { $0 == nil }.count == 1)
    }

    @Test func animationsHaveASound() {
        for kind in PetAnimationKind.allCases { #expect(PetSoundCue.cue(for: kind) != .snort) }
        #expect(PetSoundCue.cue(for: .eat) == .nom)
        #expect(PetSoundCue.cue(for: .love) == .heart)
    }

    @Test func wavHeader() {
        let data = SoundFile.wav([0, 0.5, -0.5, 1], sampleRate: 16_000)
        #expect(data.count == 44 + 8)
        #expect(String(decoding: data.prefix(4), as: UTF8.self) == "RIFF")
        #expect(String(decoding: data[8..<16], as: UTF8.self) == "WAVEfmt ")
    }

    @Test func cafMuLawIsSmallAndFaithful() throws {
        let voice = Self.voice("custom-achille")
        let samples = PetSynth.render(PetSoundDesigner.score(.call, voice: voice), sampleRate: SoundFile.notificationRate)
        let caf = SoundFile.caf(samples, sampleRate: SoundFile.notificationRate)
        #expect(caf.count == 8 + 12 + 32 + 12 + 4 + samples.count)
        #expect(caf.count < 20_000)
        #expect(String(decoding: caf.prefix(4), as: UTF8.self) == "caff")
        #expect(String(decoding: caf[8..<12], as: UTF8.self) == "desc")
        #expect(String(decoding: caf[28..<32], as: UTF8.self) == "ulaw")
        #expect(String(decoding: caf[52..<56], as: UTF8.self) == "data")
        // Decoded as a player does: close to the original.
        let decoded = caf.suffix(samples.count).map(MuLaw.decode)
        let original = samples.map(SoundFile.pcm)
        var signal = 0.0, error = 0.0
        for (a, b) in zip(original, decoded) {
            signal += Double(a) * Double(a)
            error += (Double(a) - Double(b)) * (Double(a) - Double(b))
        }
        let snr = 10 * log10(signal / max(error, 1))
        #expect(snr > 30, "SNR \(snr) dB")
        #expect(MuLaw.decode(MuLaw.encode(0)) == 0)
        #expect(MuLaw.encode(32767) == 0x80 && MuLaw.encode(-32768) == 0x00)
    }

    @Test func notificationsRespectQuietHours() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Rome"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15)))
        #expect(NotificationPlanner.plan(from: start, frequency: .never, quiet: .night, calendar: calendar, seed: 1).isEmpty)
        for frequency in [PetNotificationFrequency.fewDaily, .often] {
            for seed in UInt64(1)...20 {
                let plan = NotificationPlanner.plan(from: start, frequency: frequency, quiet: .night, calendar: calendar,
                                                    seed: seed)
                #expect(plan.count <= 64 && !plan.isEmpty)
                #expect(plan == plan.sorted())
                #expect(plan.allSatisfy { !QuietHours.night.contains($0, calendar: calendar) })
                #expect(plan.allSatisfy { $0 >= start.addingTimeInterval(600) })
                #expect(zip(plan, plan.dropFirst()).allSatisfy { $1.timeIntervalSince($0) >= NotificationPlanner.spacing })
                let perDay = Dictionary(grouping: plan) { calendar.startOfDay(for: $0) }.values.map(\.count)
                #expect(perDay.allSatisfy { frequency.perDay.contains($0) || $0 < frequency.perDay.lowerBound })
            }
        }
        let capped = NotificationPlanner.plan(from: start, frequency: .often, quiet: nil, limit: 10, calendar: calendar, seed: 2)
        #expect(capped.count == 10)
    }
}
