import Foundation

/// A pet built from parts (Pet Maker and starter pets). The rig (`PetRig`)
/// draws every frame from it, so the recipe is all a Live Activity needs:
/// a few hundred bytes instead of a sprite pack.
///
/// Raw values match `Tools/art/rig.py`, the prototype the rig is ported from.
public struct PetRecipe: Codable, Hashable, Sendable {
    public var name: String
    public var species: PetSpecies
    public var body: PetBody
    public var ears: PetEars
    public var tail: PetTail
    public var eyes: PetEyes
    public var cheeks: PetCheeks
    public var mouth: PetMouth
    public var pattern: PetPattern
    public var wings: PetWings
    public var colors: PetColors
    public var accessories: [PetAccessory]

    public init(name: String, species: PetSpecies, body: PetBody = .round, ears: PetEars = .cat,
                tail: PetTail = .cat, eyes: PetEyes = .sparkle, cheeks: PetCheeks = .blush,
                mouth: PetMouth = .cat, pattern: PetPattern = .plain, wings: PetWings = .none,
                colors: PetColors = PetColors(), accessories: [PetAccessory] = []) {
        self.name = name
        self.species = species
        self.body = body
        self.ears = ears
        self.tail = tail
        self.eyes = eyes
        self.cheeks = cheeks
        self.mouth = mouth
        self.pattern = pattern
        self.wings = wings
        self.colors = colors
        self.accessories = accessories
    }

    // Short keys: the recipe travels inside the Live Activity (4 KB in all).
    enum CodingKeys: String, CodingKey {
        case name = "n", species = "s", body = "b", ears = "e", tail = "t", eyes = "y", cheeks = "c"
        case mouth = "m", pattern = "p", wings = "w", colors = "k", accessories = "a"
    }

    /// Missing keys take the defaults: saved pets survive new parts.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PetRecipe(name: "", species: .other)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? d.name
        species = try c.decodeIfPresent(PetSpecies.self, forKey: .species) ?? d.species
        body = try c.decodeIfPresent(PetBody.self, forKey: .body) ?? d.body
        ears = try c.decodeIfPresent(PetEars.self, forKey: .ears) ?? d.ears
        tail = try c.decodeIfPresent(PetTail.self, forKey: .tail) ?? d.tail
        eyes = try c.decodeIfPresent(PetEyes.self, forKey: .eyes) ?? d.eyes
        cheeks = try c.decodeIfPresent(PetCheeks.self, forKey: .cheeks) ?? d.cheeks
        mouth = try c.decodeIfPresent(PetMouth.self, forKey: .mouth) ?? d.mouth
        pattern = try c.decodeIfPresent(PetPattern.self, forKey: .pattern) ?? d.pattern
        wings = try c.decodeIfPresent(PetWings.self, forKey: .wings) ?? d.wings
        colors = try c.decodeIfPresent(PetColors.self, forKey: .colors) ?? d.colors
        accessories = try c.decodeIfPresent([PetAccessory].self, forKey: .accessories) ?? d.accessories
    }
}

/// Colours of a recipe, `0xRRGGBB`. Outline, shades and blush are derived.
public struct PetColors: Codable, Hashable, Sendable {
    public var fur: UInt32
    public var secondary: UInt32
    public var accent: UInt32
    public var eye: UInt32
    /// Horn, beak, wings, dragon spikes.
    public var feature: UInt32
    /// Bow, cap, scarf, headphones.
    public var item: UInt32

    public init(fur: UInt32 = 0xFFF8F3, secondary: UInt32 = 0xFFFFFF, accent: UInt32 = 0xFFB8CD,
                eye: UInt32 = 0x3A2A4C, feature: UInt32 = 0xFFD36E, item: UInt32 = 0xC9A8F8) {
        self.fur = fur
        self.secondary = secondary
        self.accent = accent
        self.eye = eye
        self.feature = feature
        self.item = item
    }

    enum CodingKeys: String, CodingKey {
        case fur = "f", secondary = "s", accent = "a", eye = "e", feature = "x", item = "i"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PetColors()
        fur = try c.decodeIfPresent(UInt32.self, forKey: .fur) ?? d.fur
        secondary = try c.decodeIfPresent(UInt32.self, forKey: .secondary) ?? d.secondary
        accent = try c.decodeIfPresent(UInt32.self, forKey: .accent) ?? d.accent
        eye = try c.decodeIfPresent(UInt32.self, forKey: .eye) ?? d.eye
        feature = try c.decodeIfPresent(UInt32.self, forKey: .feature) ?? d.feature
        item = try c.decodeIfPresent(UInt32.self, forKey: .item) ?? d.item
    }
}

public enum PetBody: String, Codable, CaseIterable, Hashable, Sendable {
    case round, chubby, slim, egg, ghost, blob
    /// Long and low (dachshund, corgi, basset).
    case long
}

public enum PetEars: String, Codable, CaseIterable, Hashable, Sendable {
    case none, cat, fox, bunny, bear, mouse, puppy, unicorn, dragon, frog
    /// Long hanging ears (basset, beagle, spaniel, dachshund).
    case lop
}

public enum PetTail: String, Codable, CaseIterable, Hashable, Sendable {
    case none, cat, puff, fluffy, dragon, curl
}

public enum PetEyes: String, Codable, CaseIterable, Hashable, Sendable {
    case sparkle, dot, big, oval
}

public enum PetCheeks: String, Codable, CaseIterable, Hashable, Sendable {
    case none, blush, round, heart
    /// Droopy cheeks (bulldog, pug, saint bernard).
    case jowls
}

public enum PetMouth: String, Codable, CaseIterable, Hashable, Sendable {
    case cat, smile, beak, fang, wide, tiny
}

public enum PetPattern: String, Codable, CaseIterable, Hashable, Sendable {
    case plain, belly, spots, stripes, mask, socks, patch, mane
}

public enum PetWings: String, Codable, CaseIterable, Hashable, Sendable {
    case none, dragon, angel
}

public enum PetAccessory: String, Codable, CaseIterable, Hashable, Sendable {
    case bow, cap, crown, heartGlasses, scarf, headphones
}
