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

    /// Without `fast`, every clip at 1 fps: what a sprite pack can carry.
    /// The calm clips play at 4 fps only with `calmFast` (see `PetRig.calmFast`);
    /// `slow`: rig pets at 2 fps, as in the Live Activity.
    public static func artwork(id: String, fast: Bool = true, calmFast: Bool = false,
                               slow: Bool = false) -> PetArtwork? {
        if id == nuvola.id {
            // Nuvola's 4 fps clips are all calm ones.
            var art = PetArtwork(sheet: BuiltInArt.nuvola, fast: fast && calmFast)
            art.roles = .nuvola
            return art
        }
        return StarterPets.recipe(id: id).map { PetRig.artwork($0, fast: fast, calmFast: calmFast, slow: slow) }
    }
}
