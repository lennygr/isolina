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

    public static var all: [PetDefinition] { [nuvola] + starters }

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
