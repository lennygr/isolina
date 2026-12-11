import Foundation
import PetCore

enum ArtSource: String, Sendable {
    case builtIn, appGroup, embedded, placeholder
}

struct ResolvedArt {
    var artwork: PetArtwork
    var source: ArtSource
}

/// Decides which pixels the Live Activity draws.
enum PetArtResolver {
    static func resolve(petID: String, channel: ArtChannel, embedded: EncodedSpritePack?) -> ResolvedArt {
        switch channel {
        case .auto:
            if let art = BuiltInPets.artwork(id: petID) { return ResolvedArt(artwork: art, source: .builtIn) }
            if let art = fromAppGroup(petID) { return ResolvedArt(artwork: art, source: .appGroup) }
            if let art = fromEmbedded(embedded) { return ResolvedArt(artwork: art, source: .embedded) }
        case .appGroup:
            if let art = fromAppGroup(petID) { return ResolvedArt(artwork: art, source: .appGroup) }
        case .embedded:
            if let art = fromEmbedded(embedded) { return ResolvedArt(artwork: art, source: .embedded) }
        }
        return ResolvedArt(artwork: placeholder, source: .placeholder)
    }

    static func resolve(_ attributes: PetActivityAttributes) -> ResolvedArt {
        resolve(petID: attributes.petID, channel: attributes.channel, embedded: attributes.art)
    }

    static var placeholder: PetArtwork {
        BuiltInPets.artwork(id: BuiltInPets.nuvola.id)
            ?? PetArtwork(palette: [.clear], frameSize: PixelSize(width: 1, height: 1), clips: [:])
    }

    private static func fromAppGroup(_ petID: String) -> PetArtwork? {
        guard let pack = SharedPetStore(writable: false)?.load(petID: petID) else { return nil }
        return try? SpriteCodec.decode(pack)
    }

    private static func fromEmbedded(_ pack: EncodedSpritePack?) -> PetArtwork? {
        guard let pack else { return nil }
        return try? SpriteCodec.decode(pack)
    }
}
