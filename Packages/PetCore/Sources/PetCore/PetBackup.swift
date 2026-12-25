import Foundation

/// One pet to share (`.petpack`): its recipe, drawing or model with the
/// colours, name, style and accessories.
public struct PetPack: Codable, Hashable, Sendable {
    public static let formatName = "isolina.petpack"
    public var format = PetPack.formatName
    public var version = PetBackupCodec.version
    public var pet: PetLibrary.CustomPet
    public var style: PetRenderStyle

    public init(pet: PetLibrary.CustomPet, style: PetRenderStyle) {
        self.pet = pet
        self.style = style
    }
}

/// A value of the settings saved in a backup.
public enum BackupValue: Codable, Hashable, Sendable {
    case bool(Bool), int(Int), double(Double), string(String)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Int.self) { self = .int(v) }
        else if let v = try? c.decode(Double.self) { self = .double(v) }
        else { self = .string(try c.decode(String.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .bool(let v): try c.encode(v)
        case .int(let v): try c.encode(v)
        case .double(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        }
    }
}

/// "Backup completo" (`.isolinabackup`): every created pet, favourites,
/// styles, the active pet; settings, routine, places and diary only if chosen.
public struct IsolinaBackup: Codable, Hashable, Sendable {
    public static let formatName = "isolina.backup"
    public var format = IsolinaBackup.formatName
    public var version = PetBackupCodec.version
    public var created: Date
    public var library: PetLibrary
    public var activePetID: String?
    public var settings: [String: BackupValue]?
    public var dayOptions: DayOptions?
    public var routine: DayLearner?
    public var places: [DayPlace]?
    public var diary: DayDiary?

    public init(created: Date = .now, library: PetLibrary, activePetID: String?) {
        self.created = created
        self.library = library
        self.activePetID = activePetID
    }
}

public enum PetBackupError: Error, Equatable, Sendable {
    case tooBig
    case notIsolina
    case newerVersion(Int)
    case damaged
    case invalidPet(String)
}

/// Versioned JSON with validation: a damaged or foreign file is rejected, never trusted.
public enum PetBackupCodec {
    public static let version = 1
    public static let maxBytes = 8 * 1024 * 1024
    public static let maxPets = 500

    public static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    public static func decodePack(_ data: Data) throws -> PetPack {
        let pack: PetPack = try decode(data, format: PetPack.formatName)
        try validate(pack.pet)
        return pack
    }

    public static func decodeBackup(_ data: Data) throws -> IsolinaBackup {
        let backup: IsolinaBackup = try decode(data, format: IsolinaBackup.formatName)
        guard backup.library.custom.count <= maxPets else { throw PetBackupError.tooBig }
        for pet in backup.library.custom { try validate(pet) }
        return backup
    }

    private struct Header: Decodable {
        var format: String?
        var version: Int?
    }

    private static func decode<T: Decodable>(_ data: Data, format: String) throws -> T {
        guard data.count <= maxBytes else { throw PetBackupError.tooBig }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == format else {
            throw PetBackupError.notIsolina
        }
        let v = header.version ?? 0
        guard v >= 1 else { throw PetBackupError.damaged }
        guard v <= version else { throw PetBackupError.newerVersion(v) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw PetBackupError.damaged
        }
    }

    /// A pet that can be drawn: a known id form, a name, a readable drawing or a known model.
    public static func validate(_ pet: PetLibrary.CustomPet) throws {
        guard pet.id.hasPrefix("custom-"), pet.id.count <= 64,
              !PetLibrary.cleanName(pet.recipe.name).isEmpty else { throw PetBackupError.invalidPet(pet.id) }
        if let pixel = pet.pixel, pixel.colors.count > 16 || pixel.sprite == nil {
            throw PetBackupError.invalidPet(pet.id)
        }
        if let model = pet.model, !PhotoModels.ids.contains(model.model) {
            throw PetBackupError.invalidPet(pet.id)
        }
    }
}

extension PetLibrary {
    /// What to do with a pet already in the library.
    public enum DuplicateChoice: String, CaseIterable, Sendable { case replace, keepBoth }

    /// The pets of `pets` already in the library.
    public func duplicates(of pets: [CustomPet]) -> [CustomPet] {
        pets.filter { pet in custom.contains { $0.id == pet.id } }
    }

    /// Adds `pets` with their style and favourite mark. A duplicate is
    /// replaced or kept beside with a new id. Returns old id → id in the library.
    @discardableResult
    public mutating func importPets(_ pets: [CustomPet], styles: [String: PetRenderStyle] = [:],
                                    favorites: Set<String> = [], duplicates: DuplicateChoice) -> [String: String] {
        var ids: [String: String] = [:]
        for var pet in pets {
            let old = pet.id
            // Achille and Leo (old backups): already in the app; their mark and style only.
            if BuiltInPets.houseDogIDs.contains(old) {
                if let style = styles[old] { setStyle(style, for: old) }
                if favorites.contains(old) { self.favorites.insert(old) }
                ids[old] = old
                continue
            }
            if duplicates == .keepBoth, custom.contains(where: { $0.id == pet.id }) {
                pet.id = "custom-\(UUID().uuidString.prefix(8).lowercased())"
            }
            save(pet)
            added.insert(pet.id)
            setStyle(styles[old] ?? .pixelKawaii, for: pet.id)
            setFavorite(pet.id, favorites.contains(old))
            ids[old] = pet.id
        }
        return ids
    }

    /// Restores a backup's pets, favourites and styles (built-in pets too).
    @discardableResult
    public mutating func restore(_ backup: PetLibrary, duplicates: DuplicateChoice) -> [String: String] {
        let ids = importPets(backup.custom, styles: backup.styles, favorites: backup.favorites, duplicates: duplicates)
        let builtIn = { (id: String) in !id.hasPrefix("custom-") || BuiltInPets.houseDogIDs.contains(id) }
        for id in backup.favorites where builtIn(id) { favorites.insert(id) }
        for (id, style) in backup.styles where builtIn(id) { styles[id] = style }
        added.formUnion(backup.added)
        return ids
    }
}
