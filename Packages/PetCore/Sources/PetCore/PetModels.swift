import Foundation

/// Animations every pet must support. Missing ones fall back to `idle`.
public enum PetAnimationKind: String, Codable, CaseIterable, Hashable, Sendable {
    case idle, blink, sleep, eat, run, happy, love, tired, dance, wave, stretch

    /// The small badge shown in the compact trailing slot for this animation.
    public var badge: PetBadgeKind {
        switch self {
        case .sleep, .tired: .zzz
        case .happy, .dance, .wave, .stretch, .run: .sparkle
        case .love: .hearts
        case .idle, .blink, .eat: .heart
        }
    }
}

/// Generic badges (not tied to a pet).
public enum PetBadgeKind: String, Codable, CaseIterable, Hashable, Sendable {
    case heart, zzz, sparkle, hearts
}

public enum PetSpecies: String, Codable, CaseIterable, Hashable, Sendable {
    case cat, bunny, hamster, dog, redPanda, penguin, bear, frog, unicorn, dragon, ghost, mochi, other
}

/// Render styles are modes of the renderer, not separate assets.
public enum PetRenderStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case pixelKawaii, softPastel, claySticker
}

/// How the pet is animated inside the Live Activity.
public enum PetAnimationMode: String, Codable, CaseIterable, Hashable, Sendable {
    /// Font + timer masks (public API, App Store safe). ~1 fps.
    case timer
    /// Rotating arc masks. Needs a private API: only with SMOOTH_PRIVATE_API.
    case smooth
    /// One pose, changes only when the Live Activity is updated.
    case still
}

/// Describes a pet of the collection.
public struct PetDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var species: PetSpecies
    public var style: PetRenderStyle
    public var palette: [RGBA]
    /// Animations provided by the artwork (others fall back to idle).
    public var animations: [PetAnimationKind]
    public var author: String
    public var version: Int

    public init(id: String, name: String, species: PetSpecies, style: PetRenderStyle, palette: [RGBA],
                animations: [PetAnimationKind], author: String, version: Int) {
        self.id = id
        self.name = name
        self.species = species
        self.style = style
        self.palette = palette
        self.animations = animations
        self.author = author
        self.version = version
    }
}
