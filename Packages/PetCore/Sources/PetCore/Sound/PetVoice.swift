import Foundation

/// How a pet sounds, drawn from its recipe: every pet, built-in, created or
/// from a photo, has its own voice. Big round pets are low and slow, small
/// ones squeak; the id adds a little of its own, the same at every launch.
public struct PetVoice: Hashable, Sendable {
    public var species: PetSpecies
    /// Middle of the voice, Hz.
    public var pitch: Double
    /// Above 1 talks faster.
    public var speed: Double
    /// 0 dark and round ... 1 thin and bright.
    public var brightness: Double
    /// Share of breath in the voice, 0...1.
    public var breath: Double
    /// Snorts, and snores like a bulldog: chubby with a wide mouth.
    public var snorty: Bool
    public var seed: UInt64

    /// Pets without a recipe (Nuvola) sound like their species.
    public init(species: PetSpecies, recipe: PetRecipe?, id: String) {
        let base = Self.species[species] ?? (520, 1, 0.08)
        var pitch = base.pitch, speed = base.speed, breath = base.breath
        var brightness = 0.0
        if let r = recipe {
            let body = Self.body[r.body] ?? (1, 1)
            pitch *= body.pitch * (Self.ears[r.ears] ?? 1) * (Self.eyes[r.eyes] ?? 1) * (Self.mouth[r.mouth] ?? 1)
            speed *= body.speed
            if r.body == .chubby { breath += 0.05 }
            brightness = r.mouth == .tiny || r.mouth == .beak ? 0.08 : r.mouth == .wide ? -0.08 : 0
        }
        seed = SoundRandom.seed(id)
        var random = SoundRandom(seed: seed)
        pitch *= random.between(0.94, 1.06)
        speed *= random.between(0.95, 1.05)
        self.species = species
        self.pitch = pitch
        self.speed = speed
        self.breath = min(breath, 0.6)
        self.brightness = min(max(log2(pitch / 140) / log2(1600.0 / 140) + brightness, 0), 1)
        snorty = recipe.map { $0.body == .chubby && $0.mouth == .wide } ?? false
    }

    static let species: [PetSpecies: (pitch: Double, speed: Double, breath: Double)] = [
        .cat: (560, 1, 0.08), .bunny: (880, 1.15, 0.1), .hamster: (1250, 1.3, 0.06), .dog: (300, 1, 0.12),
        .redPanda: (760, 1.1, 0.08), .penguin: (420, 0.95, 0.1), .bear: (170, 0.82, 0.18),
        .frog: (200, 0.95, 0.1), .unicorn: (680, 1, 0.1), .dragon: (240, 0.9, 0.22),
        .ghost: (330, 0.85, 0.45), .mochi: (620, 1.05, 0.05), .other: (520, 1, 0.08),
    ]
    static let body: [PetBody: (pitch: Double, speed: Double)] = [
        .round: (1, 1), .chubby: (0.78, 0.9), .slim: (1.15, 1.08), .egg: (1.05, 1), .ghost: (1, 0.92), .blob: (1.08, 0.95),
    ]
    static let ears: [PetEars: Double] = [
        .fox: 1.02, .bunny: 1.06, .bear: 0.95, .mouse: 1.06, .puppy: 1.05, .unicorn: 1.03, .dragon: 0.92, .frog: 0.97,
    ]
    static let eyes: [PetEyes: Double] = [.sparkle: 1.04, .dot: 0.97, .big: 1.08]
    static let mouth: [PetMouth: Double] = [.smile: 1.02, .beak: 1.04, .fang: 0.95, .wide: 0.92, .tiny: 1.08]
}

extension PetLibrary.Entry {
    /// The voice of a library pet.
    public var voice: PetVoice { PetVoice(species: species, recipe: recipe, id: id) }
}
