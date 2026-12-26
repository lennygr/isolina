import Foundation

/// The library's categories ("Dogs and cats", "Cuddly animals"…).
public enum LibraryCategory: String, CaseIterable, Hashable, Sendable {
    case dogsCats, cuddly, fantasy, food, mine, created

    /// The pets that came with Isolina's own story.
    static let myPets: Set<String> = ["nuvola", "custom-achille", "custom-leo"]

    /// Where a pet goes: its own category first. A pet made by the person is
    /// in "Made by me" and also in the category of its species.
    public static func of(_ entry: PetLibrary.Entry) -> [LibraryCategory] {
        if myPets.contains(entry.id) { return [.mine] }
        if let gallery = BuiltInPets.galleryCategory(id: entry.id).flatMap(LibraryCategory.init(rawValue:)) {
            return [gallery]
        }
        let bySpecies = of(entry.species)
        return entry.isCustom ? [.created, bySpecies] : [bySpecies]
    }

    public static func of(_ species: PetSpecies) -> LibraryCategory {
        switch species {
        case .cat, .dog: .dogsCats
        case .unicorn, .dragon, .ghost: .fantasy
        case .mochi: .food
        case .bunny, .hamster, .redPanda, .penguin, .bear, .frog, .other: .cuddly
        }
    }
}
