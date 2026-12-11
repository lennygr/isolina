import Foundation

/// The starter pets: recipes drawn by the rig (as `STARTERS` in `Tools/art/rig.py`).
public enum StarterPets {
    public static let recipes: [(id: String, recipe: PetRecipe)] = [
        ("miele", PetRecipe(name: "Miele", species: .cat, pattern: .stripes,
                            colors: PetColors(fur: 0xFFD29A, secondary: 0xF6A96A, accent: 0xFFB8B0, item: 0x9FD8C8),
                            accessories: [.bow])),
        ("batuffolo", PetRecipe(name: "Batuffolo", species: .bunny, body: .slim, ears: .bunny, tail: .puff,
                                eyes: .oval, mouth: .tiny,
                                colors: PetColors(fur: 0xFFFFFF, secondary: 0xFFFFFF, accent: 0xFFC2D6, item: 0xA9C8FF),
                                accessories: [.scarf])),
        ("nocciola", PetRecipe(name: "Nocciola", species: .hamster, body: .chubby, ears: .mouse, tail: .none,
                               eyes: .dot, cheeks: .round, pattern: .belly,
                               colors: PetColors(fur: 0xF7C98B, secondary: 0xFFF4E2, accent: 0xFFB3A7))),
        ("biscotto", PetRecipe(name: "Biscotto", species: .dog, ears: .puppy, tail: .curl, mouth: .smile,
                               pattern: .patch,
                               colors: PetColors(fur: 0xFFF1DC, secondary: 0xC99067, accent: 0xFFB8CD, item: 0x7FC4FF),
                               accessories: [.cap])),
        ("cannella", PetRecipe(name: "Cannella", species: .redPanda, ears: .fox, tail: .fluffy, pattern: .mask,
                               colors: PetColors(fur: 0xE9824C, secondary: 0xFFF6EC, accent: 0xFFB8B0))),
        ("pallino", PetRecipe(name: "Pallino", species: .penguin, body: .egg, ears: .none, tail: .none, eyes: .dot,
                              mouth: .beak, pattern: .belly,
                              colors: PetColors(fur: 0x4A5C8C, secondary: 0xFFFFFF, accent: 0xFFB8CD,
                                                feature: 0xFFB648, item: 0xFF8DA8),
                              accessories: [.scarf])),
        ("cacao", PetRecipe(name: "Cacao", species: .bear, body: .chubby, ears: .bear, tail: .none, eyes: .dot,
                            pattern: .belly,
                            colors: PetColors(fur: 0xB98361, secondary: 0xF1D3B5, accent: 0xE9A08A, item: 0xA6E3C8),
                            accessories: [.headphones])),
        ("pistacchio", PetRecipe(name: "Pistacchio", species: .frog, ears: .frog, tail: .none, mouth: .wide,
                                 pattern: .belly,
                                 colors: PetColors(fur: 0x9EDC8A, secondary: 0xEFF8C9, accent: 0xFFB8CD),
                                 accessories: [.crown])),
        ("stellina", PetRecipe(name: "Stellina", species: .unicorn, ears: .unicorn, eyes: .big, mouth: .smile,
                               pattern: .mane,
                               colors: PetColors(fur: 0xFFFBFF, secondary: 0xF7A8D8, accent: 0xFFC6E0, feature: 0xFFD86E))),
        ("scintilla", PetRecipe(name: "Scintilla", species: .dragon, ears: .dragon, tail: .dragon, mouth: .fang,
                                pattern: .belly, wings: .dragon,
                                colors: PetColors(fur: 0xA8E6CF, secondary: 0xFFF2C2, accent: 0xFFB8CD, feature: 0xC6A8F2))),
        ("bubu", PetRecipe(name: "Bubù", species: .ghost, body: .ghost, ears: .none, tail: .none, eyes: .oval,
                           mouth: .tiny, colors: PetColors(fur: 0xF6F3FF, secondary: 0xF6F3FF, accent: 0xFFC2D6),
                           accessories: [.heartGlasses])),
        ("mochi", PetRecipe(name: "Mochi", species: .mochi, body: .blob, ears: .none, tail: .none, eyes: .dot,
                            cheeks: .round, mouth: .tiny,
                            colors: PetColors(fur: 0xFFE3EC, secondary: 0xFFFFFF, accent: 0xFFB0C8))),
    ]

    public static func recipe(id: String) -> PetRecipe? {
        recipes.first { $0.id == id }?.recipe
    }

    public static func definition(id: String, recipe r: PetRecipe) -> PetDefinition {
        PetDefinition(id: id, name: r.name, species: r.species, style: .pixelKawaii, palette: PetRig.palette(r),
                      animations: PetAnimationKind.allCases, author: "Isolina", version: 1)
    }
}
