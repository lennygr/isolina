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

    public static var all: [PetDefinition] { [nuvola] }

    public static func definition(id: String) -> PetDefinition? {
        all.first { $0.id == id }
    }

    public static func artwork(id: String) -> PetArtwork? {
        switch id {
        case nuvola.id: PetArtwork(sheet: BuiltInArt.nuvola)
        default: nil
        }
    }
}
