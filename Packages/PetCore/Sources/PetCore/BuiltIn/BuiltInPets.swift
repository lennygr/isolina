import Foundation

/// Pets shipped with the app.
public enum BuiltInPets {
    public static let nuvola = PetDefinition(
        id: "nuvola",
        name: "Nuvola",
        species: .cat,
        style: .pixelKawaii,
        palette: BuiltInArt.nuvola.palette,
        animations: PetArtwork(sheet: BuiltInArt.nuvola).availableAnimations,
        author: "Isolina",
        version: 1
    )

    /// Recipe pets drawn by the rig.
    public static let starters: [PetDefinition] = StarterPets.recipes.map {
        StarterPets.definition(id: $0.id, recipe: $0.recipe)
    }

    /// The gallery (`Tools/art/gallery_pets.py`): drawn by hand like Nuvola.
    public static let gallery: [PetDefinition] = BuiltInArt.galleryCatalog.map {
        PetDefinition(id: $0.id, name: $0.name, species: gallerySpecies[$0.id] ?? .other, style: .pixelKawaii,
                      palette: $0.sheet.palette, animations: PetArtwork(sheet: $0.sheet).availableAnimations,
                      author: "Isolina", version: 1)
    }

    /// The gallery's category of a pet: dogsCats, cuddly, fantasy or food.
    public static func galleryCategory(id: String) -> String? {
        BuiltInArt.galleryCatalog.first { $0.id == id }?.category
    }

    /// The gallery pet's own animal ("carlino", "capibara"…), for the search.
    public static func gallerySpeciesName(id: String) -> String? {
        BuiltInArt.galleryCatalog.first { $0.id == id }?.species
    }

    static let gallerySpecies: [String: PetSpecies] = [
        "gallery-bao": .dog, "gallery-kiko": .dog, "gallery-luna": .cat, "gallery-koko": .bear,
        "gallery-gelly": .mochi, "gallery-fiammy": .dragon, "gallery-boba": .mochi, "gallery-riso": .mochi,
        "gallery-cupi": .mochi,
    ]

    public static var all: [PetDefinition] { [nuvola] + starters + gallery }

    public static func definition(id: String) -> PetDefinition? {
        all.first { $0.id == id }
    }

    /// The pets drawn by hand, one pose per animation: their sheet and style roles.
    /// Achille and Leo live in the library as pets from a photo (`HouseDogs`):
    /// their `PixelPet` is only the fallback and what the Live Activity carries.
    public static func handDrawn(id: String) -> (sheet: PixelArtSheet, roles: StyleRoles)? {
        switch id {
        case nuvola.id: (BuiltInArt.nuvola, .nuvola)
        case "custom-achille": (BuiltInArt.achille, BuiltInArt.achilleRoles)
        case "custom-leo": (BuiltInArt.leo, BuiltInArt.leoRoles)
        default: gallerySheet(id: id)
        }
    }

    /// One gallery sheet only: `galleryCatalog` would build all twelve, and
    /// they would stay in the widget's memory.
    static func gallerySheet(id: String) -> (sheet: PixelArtSheet, roles: StyleRoles)? {
        guard id.hasPrefix("gallery-") else { return nil }
        return switch id {
        case "gallery-bao": (BuiltInArt.galleryBao, BuiltInArt.galleryBaoRoles)
        case "gallery-kiko": (BuiltInArt.galleryKiko, BuiltInArt.galleryKikoRoles)
        case "gallery-luna": (BuiltInArt.galleryLuna, BuiltInArt.galleryLunaRoles)
        case "gallery-capi": (BuiltInArt.galleryCapi, BuiltInArt.galleryCapiRoles)
        case "gallery-koko": (BuiltInArt.galleryKoko, BuiltInArt.galleryKokoRoles)
        case "gallery-lilo": (BuiltInArt.galleryLilo, BuiltInArt.galleryLiloRoles)
        case "gallery-gelly": (BuiltInArt.galleryGelly, BuiltInArt.galleryGellyRoles)
        case "gallery-fiammy": (BuiltInArt.galleryFiammy, BuiltInArt.galleryFiammyRoles)
        case "gallery-kitsu": (BuiltInArt.galleryKitsu, BuiltInArt.galleryKitsuRoles)
        case "gallery-boba": (BuiltInArt.galleryBoba, BuiltInArt.galleryBobaRoles)
        case "gallery-riso": (BuiltInArt.galleryRiso, BuiltInArt.galleryRisoRoles)
        case "gallery-cupi": (BuiltInArt.galleryCupi, BuiltInArt.galleryCupiRoles)
        default: nil
        }
    }

    /// Without `fast`, every clip at 1 fps: what a sprite pack can carry.
    /// The calm clips play at 4 fps only with `calmFast` (see `PetRig.calmFast`);
    /// `slow`: the lively clips at 2 fps, as in the Live Activity. `kinds`:
    /// only those clips (hand-drawn pets).
    public static func artwork(id: String, fast: Bool = true, calmFast: Bool = false,
                               slow: Bool = false, kinds: Set<PetAnimationKind>? = nil) -> PetArtwork? {
        if let hand = handDrawn(id: id) {
            return PetArtwork(handDrawn: hand.sheet, roles: hand.roles, fast: fast, calmFast: calmFast,
                              slow: slow, kinds: kinds)
        }
        return StarterPets.recipe(id: id).map { PetRig.artwork($0, fast: fast, calmFast: calmFast, slow: slow) }
    }
}
