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
    public static func artwork(id: String, fast: Bool = true) -> PetArtwork? {
        if id == nuvola.id {
            var art = PetArtwork(sheet: BuiltInArt.nuvola, fast: fast)
            art.roles = .nuvola
            return art
        }
        return StarterPets.recipe(id: id).map { PetRig.artwork($0, fast: fast) }
    }
}
