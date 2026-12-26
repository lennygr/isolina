import Foundation

/// "Model + photo colours" (pet from a photo 2.0): a pixel model drawn by hand
/// for the species (`Tools/art/photo_models.py`, every pose of every
/// animation), coloured like the animal in the photo. The photo gives only the
/// look: colours, spots or stripes, and for dogs the build and the ears.
public struct PhotoModelPet: Codable, Hashable, Sendable {
    /// Where the second colour goes.
    public enum Spots: String, Codable, CaseIterable, Hashable, Sendable {
        case none, head, body, both, stripes
    }

    /// A model of `PhotoModels.ids` ("dog_medium_floppy", "cat", "bird"…).
    public var model: String
    public var fur: UInt32
    /// Belly, muzzle and paws.
    public var belly: UInt32
    /// Inner ears, beak, fins, the turtle's skin.
    public var accent: UInt32
    /// Spots and stripes.
    public var patch: UInt32
    public var eyes: UInt32
    public var spots: Spots
    /// Worn on every pose (bow, cap, crown...).
    public var accessories: [PetAccessory]?

    public init(model: String, fur: UInt32, belly: UInt32, accent: UInt32, patch: UInt32,
                eyes: UInt32 = 0x2A1E24, spots: Spots = .none, accessories: [PetAccessory]? = nil) {
        self.accessories = accessories
        self.model = model
        self.fur = fur
        self.belly = belly
        self.accent = accent
        self.patch = patch
        self.eyes = eyes
        self.spots = spots
    }

    enum CodingKeys: String, CodingKey {
        case model = "m", fur = "f", belly = "b", accent = "a", patch = "p", eyes = "e", spots = "s", accessories = "x"
    }
}

public enum PhotoModels {
    public static var ids: [String] { BuiltInArt.photoModelIDs }

    /// Palette slots of every model (see `photo_models.py`).
    enum Slot {
        static let outline = 1, fur = 2, furShade = 3, belly = 4, bellyShade = 5, accent = 6, accentShade = 7
        static let headPatch = 8, bodyPatch = 9, eye = 12, shine = 13
    }

    public static let roles = StyleRoles(outline: Slot.outline, fur: Slot.fur, eye: Slot.eye, shine: Slot.shine)

    /// The model of an animal; for dogs the breed's build and ears.
    public static func model(for animal: PhotoAnimal, breed: BreedLook.Parts? = nil) -> String {
        switch animal {
        case .smallDog, .mediumDog, .largeDog:
            let size = animal == .smallDog ? "small" : animal == .largeDog ? "large" : "medium"
            let ears: String
            switch breed?.ears {
            case .fox?: ears = "erect"
            case .lop?: ears = "long"
            case .some: ears = "floppy"
            case nil: ears = animal == .smallDog ? "erect" : "floppy"
            }
            return "dog_\(size)_\(ears)"
        case .cat: return "cat"
        case .rabbit: return "rabbit"
        case .hamster, .guineaPig, .chinchilla, .bear, .panda: return "rodent"
        case .ferret, .hedgehog, .fox, .monkey: return "small_quad"
        case .horse, .donkey, .cow, .pig, .sheep, .goat: return "large_quad"
        case .smallBird, .penguin: return "bird"
        case .parrot: return "parrot"
        case .chicken: return "fowl"
        case .duck: return "duck"
        case .fish: return "fish"
        case .turtle: return "turtle"
        case .lizard, .snake: return "lizard"
        case .frog: return "frog"
        case .insect: return "insect"
        }
    }

    /// The model's own colours (before the photo's).
    public static func defaults(_ model: String) -> PhotoModelPet {
        let p = BuiltInArt.photoModel(model)?.palette ?? []
        func c(_ i: Int) -> UInt32 { i < p.count ? hex(p[i]) : 0x888888 }
        let insect = model == "insect"
        return PhotoModelPet(model: model, fur: c(Slot.fur), belly: c(Slot.belly), accent: c(Slot.accent),
                             patch: insect ? c(Slot.bodyPatch) : mix(c(Slot.fur), 0x000000, 0.45), eyes: c(Slot.eye),
                             spots: insect ? .body : .none)
    }

    /// The pet: the model of `animal`, coloured like the photo.
    public static func pet(animal: PhotoAnimal, analysis: PhotoLook.Analysis?, breed: BreedLook.Parts? = nil)
        -> PhotoModelPet {
        var pet = defaults(model(for: animal, breed: breed))
        guard let a = analysis else { return pet }
        pet.fur = a.fur
        let second = a.secondary != a.fur
        pet.belly = second && (a.pattern == .belly || a.pattern == .socks) ? a.secondary : mix(a.fur, 0xFFFFFF, 0.6)
        if second { pet.patch = a.secondary }
        switch a.pattern {
        case .mask: pet.spots = .head
        case .patch: pet.spots = .body
        case .spots: pet.spots = .both
        case .stripes: pet.spots = .stripes
        default: if pet.model != "insect" { pet.spots = .none }
        }
        // Ears of dogs with drooping ears: a little darker than the fur.
        if pet.model.hasSuffix("floppy") || pet.model.hasSuffix("long") { pet.accent = mix(a.fur, 0x000000, 0.22) }
        return pet
    }

    /// The colours of the 16 slots.
    public static func palette(_ pet: PhotoModelPet) -> [RGBA] {
        guard var p = BuiltInArt.photoModel(pet.model)?.palette, p.count >= 16 else { return [] }
        func set(_ i: Int, _ c: UInt32) { p[i] = RGBA(hex: c << 8 | 0xFF) }
        set(Slot.outline, outline(pet.fur))
        set(Slot.fur, pet.fur)
        set(Slot.furShade, mix(pet.fur, 0x000000, 0.18))
        set(Slot.belly, pet.belly)
        set(Slot.bellyShade, mix(pet.belly, 0x000000, 0.12))
        set(Slot.accent, pet.accent)
        set(Slot.accentShade, mix(pet.accent, 0x000000, 0.18))
        let head = pet.spots == .head || pet.spots == .both
        let body = pet.spots == .body || pet.spots == .both || pet.spots == .stripes
        set(Slot.headPatch, head ? pet.patch : pet.fur)
        set(Slot.bodyPatch, body ? pet.patch : pet.fur)
        set(Slot.eye, pet.eyes)
        return p
    }

    /// The model's drawings in the pet's colours (stripes painted on the fur).
    public static func sheet(_ pet: PhotoModelPet) -> PixelArtSheet? {
        guard let base = BuiltInArt.photoModel(pet.model) else { return nil }
        let colours = palette(pet)
        guard pet.spots == .stripes else { return base.recolored(colours) }
        return base.recolored(colours) { striped($0) }
    }

    public static func artwork(_ pet: PhotoModelPet, fast: Bool = true, calmFast: Bool = false, slow: Bool = false,
                               kinds: Set<PetAnimationKind>? = nil) -> PetArtwork? {
        sheet(pet).map {
            let art = PetArtwork(handDrawn: $0, roles: roles, fast: fast, calmFast: calmFast, slow: slow, kinds: kinds)
            guard let worn = pet.accessories, !worn.isEmpty else { return art }
            return DayDressing.accessorize(art, worn)
        }
    }

    /// Stripes: two rows of patch colour every six on the fur, counted from the
    /// top of the pet, so they move with it.
    static func striped(_ sprite: PixelSprite) -> PixelSprite {
        var out = sprite
        guard let box = sprite.opaqueBounds else { return out }
        let fur = UInt8(Slot.fur), shade = UInt8(Slot.furShade), body = UInt8(Slot.bodyPatch)
        let head = UInt8(Slot.headPatch)
        for y in 0..<sprite.height {
            let onStripe = (y - box.y) % 6 >= 4
            for x in 0..<sprite.width {
                let v = sprite[x, y]
                if v == body || v == head {
                    out[x, y] = fur
                }
                if onStripe, v == fur || v == shade || v == body {
                    out[x, y] = body
                }
            }
        }
        return out
    }

    static func hex(_ c: RGBA) -> UInt32 { UInt32(c.r) << 16 | UInt32(c.g) << 8 | UInt32(c.b) }

    /// `amount` of `b` in `a` (0xRRGGBB).
    public static func mix(_ a: UInt32, _ b: UInt32, _ amount: Double) -> UInt32 {
        var out: UInt32 = 0
        for shift: UInt32 in [16, 8, 0] {
            let ca = Double((a >> shift) & 0xFF), cb = Double((b >> shift) & 0xFF)
            out |= UInt32((ca * (1 - amount) + cb * amount).rounded()) << shift
        }
        return out
    }

    /// A dark outline in the fur's hue (as the model's own).
    static func outline(_ fur: UInt32) -> UInt32 {
        let r = Double((fur >> 16) & 0xFF), g = Double((fur >> 8) & 0xFF), b = Double(fur & 0xFF)
        return UInt32(r * 0.32 + 0x30 * 0.3) << 16 | UInt32(g * 0.28 + 0x22 * 0.3) << 8 | UInt32(b * 0.3 + 0x2A * 0.3)
    }
}
