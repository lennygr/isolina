import Foundation

/// The user's pets: the ones made with the Pet Maker, favourites and the
/// render style chosen for each pet (built-in ones included). Saved as JSON
/// by the app (App Group container when there is one, else Documents).
public struct PetLibrary: Codable, Hashable, Sendable {
    public struct CustomPet: Codable, Hashable, Sendable, Identifiable {
        public var id: String
        public var recipe: PetRecipe
        /// Pets pixelated from a photo: their drawing. The recipe keeps the
        /// name and species, and a look-alike drawn if the drawing cannot be.
        public var pixel: PixelPet?
        public var created: Date
        /// "Model + photo colours": drawn from the species' model, before the pixel drawing.
        public var model: PhotoModelPet? = nil

        public init(id: String = "custom-\(UUID().uuidString.prefix(8).lowercased())", recipe: PetRecipe,
                    pixel: PixelPet? = nil, created: Date = .now, model: PhotoModelPet? = nil) {
            self.id = id
            self.recipe = recipe
            self.pixel = pixel
            self.created = created
            self.model = model
        }
    }

    /// A pet as the library shows it.
    public struct Entry: Hashable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var species: PetSpecies
        public var style: PetRenderStyle
        /// Rig pets: drawn from this. Nil for sheet pets (Nuvola).
        public var recipe: PetRecipe?
        /// Pets from a photo: drawn from this rather than from the recipe.
        public var pixel: PixelPet? = nil
        /// Pets from a species model: drawn from this first.
        public var model: PhotoModelPet? = nil
        public var isCustom: Bool
        public var isFavorite: Bool
    }

    public var version = 1
    public var custom: [CustomPet] = []
    public var favorites: Set<String> = []
    public var styles: [String: PetRenderStyle] = [:]
    /// Pets the app added by itself (`addOnce`): remembered after they are
    /// deleted, so they do not come back.
    public var added: Set<String> = []

    public init() {}

    enum CodingKeys: String, CodingKey { case version, custom, favorites, styles, added }

    /// Missing keys take the defaults, so an older file still opens.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        custom = try c.decodeIfPresent([CustomPet].self, forKey: .custom) ?? []
        favorites = try c.decodeIfPresent(Set<String>.self, forKey: .favorites) ?? []
        styles = try c.decodeIfPresent([String: PetRenderStyle].self, forKey: .styles) ?? [:]
        added = try c.decodeIfPresent(Set<String>.self, forKey: .added) ?? []
    }

    public static let maxNameLength = 20
    /// Also a byte limit: emoji names must not push the Live Activity past 4 KB.
    public static let maxNameBytes = 64

    public func style(of id: String) -> PetRenderStyle { styles[id] ?? .pixelKawaii }

    /// The recipe of a rig pet (custom or starter).
    public func recipe(id: String) -> PetRecipe? {
        custom.first { $0.id == id }?.recipe ?? StarterPets.recipe(id: id)
    }

    /// Built-in pets first, then the custom ones (newest first).
    public var entries: [Entry] {
        let builtIn = BuiltInPets.all.map { pet in
            Entry(id: pet.id, name: pet.name, species: pet.species, style: style(of: pet.id),
                  recipe: StarterPets.recipe(id: pet.id), isCustom: false, isFavorite: favorites.contains(pet.id))
        }
        let mine = custom.sorted { $0.created > $1.created }.map { pet in
            Entry(id: pet.id, name: pet.recipe.name, species: pet.recipe.species, style: style(of: pet.id),
                  recipe: pet.recipe, pixel: pet.pixel, model: pet.model, isCustom: true,
                  isFavorite: favorites.contains(pet.id))
        }
        return builtIn + mine
    }

    public func entry(id: String) -> Entry? { entries.first { $0.id == id } }

    /// The pet's drawings (nil for an unknown id).
    public func artwork(id: String) -> PetArtwork? {
        // Drawn by hand (Achille, Leo): their own sheet, not the photo drawing.
        if BuiltInPets.handDrawn(id: id) != nil { return BuiltInPets.artwork(id: id) }
        if let pet = custom.first(where: { $0.id == id }) {
            if let model = pet.model, let art = PhotoModels.artwork(model) { return art }
            if let pixel = pet.pixel, pixel.sprite != nil { return PixelPetRig.artwork(pixel) }
            return PetRig.artwork(pet.recipe)
        }
        return BuiltInPets.artwork(id: id)
    }

    /// Achille and Leo were pets in the library: now built in, under the same
    /// ids (favourite, style and active pet stay). True if the library changed.
    @discardableResult
    public mutating func dropBuiltIns() -> Bool {
        let before = custom.count
        custom.removeAll { BuiltInPets.houseDogIDs.contains($0.id) }
        return custom.count != before
    }

    /// Adds or replaces a custom pet; the name is trimmed and shortened.
    public mutating func save(_ pet: CustomPet) {
        // Built-in pets (an old backup's Achille and Leo) are never created pets.
        guard !BuiltInPets.houseDogIDs.contains(pet.id) else { return }
        var pet = pet
        pet.recipe.name = Self.cleanName(pet.recipe.name)
        if let i = custom.firstIndex(where: { $0.id == pet.id }) {
            custom[i] = pet
        } else {
            custom.append(pet)
        }
    }

    /// Adds each pet once: never twice, never again once deleted. True if
    /// the library changed.
    @discardableResult
    public mutating func addOnce(_ pets: [CustomPet]) -> Bool {
        var changed = false
        for pet in pets where !added.contains(pet.id) {
            added.insert(pet.id)
            if !custom.contains(where: { $0.id == pet.id }) { save(pet) }
            changed = true
        }
        return changed
    }

    public mutating func delete(id: String) {
        custom.removeAll { $0.id == id }
        favorites.remove(id)
        styles[id] = nil
    }

    public mutating func setFavorite(_ id: String, _ on: Bool) {
        if on { favorites.insert(id) } else { favorites.remove(id) }
    }

    public mutating func setStyle(_ style: PetRenderStyle, for id: String) {
        styles[id] = style == .pixelKawaii ? nil : style
    }

    public static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var clean = ""
        for character in trimmed.prefix(maxNameLength) {
            guard clean.utf8.count + character.utf8.count <= maxNameBytes else { break }
            clean.append(character)
        }
        return clean
    }

    // MARK: JSON

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decoded(from data: Data) throws -> PetLibrary {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PetLibrary.self, from: data)
    }
}
