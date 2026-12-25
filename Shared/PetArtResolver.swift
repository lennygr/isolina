import Foundation
import PetCore

enum ArtSource: String, Sendable {
    case builtIn, appGroup, embedded, placeholder, recipe
}

struct ResolvedArt {
    var artwork: PetArtwork
    var source: ArtSource
}

/// Decides which pixels the Live Activity draws: lively clips at 2 fps (the
/// app keeps 4), so the widget stays within its 20 MB.
enum PetArtResolver {
    static func resolve(petID: String, channel: ArtChannel, embedded: EncodedSpritePack?) -> ResolvedArt {
        switch channel {
        case .auto:
            if let art = BuiltInPets.artwork(id: petID, slow: true) { return ResolvedArt(artwork: art, source: .builtIn) }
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

    /// The pet of `state` (rig pets: drawn from the recipe, only the clip
    /// shown), else the one of the attributes.
    static func resolve(_ attributes: PetActivityAttributes, state: PetActivityAttributes.ContentState) -> ResolvedArt {
        var resolved = resolvePet(attributes, state: state)
        // The activity's object and the worn things, on any pet.
        if state.activity != nil || !(state.wear ?? []).isEmpty {
            resolved.artwork = DayDressing.dress(resolved.artwork, activity: state.activity, wear: state.wear ?? [])
        }
        return resolved
    }

    private static func resolvePet(_ attributes: PetActivityAttributes,
                                   state: PetActivityAttributes.ContentState) -> ResolvedArt {
        guard let pet = state.pet else { return resolve(attributes) }
        // Drawn by hand (Nuvola, Achille, Leo): their sheet, only the clip shown.
        // Nuvola keeps the art channel chosen in Diagnostics.
        if pet.id != BuiltInPets.nuvola.id || attributes.channel == .auto, BuiltInPets.handDrawn(id: pet.id) != nil,
           let art = BuiltInPets.artwork(id: pet.id, calmFast: PetRig.calmFast(pet.style), slow: true,
                                         kinds: [state.animation]) {
            return ResolvedArt(artwork: art, source: .builtIn)
        }
        if let model = pet.model, let art = PhotoModels.artwork(model, calmFast: PetRig.calmFast(pet.style),
                                                                 slow: true, kinds: [state.animation]) {
            return ResolvedArt(artwork: art, source: .recipe)
        }
        if let pixel = pet.pixel, pixel.sprite != nil {
            return ResolvedArt(artwork: PixelPetRig.artwork(pixel, slow: true), source: .recipe)
        }
        if let recipe = pet.recipe {
            let art = PetRig.artwork(recipe, calmFast: PetRig.calmFast(pet.style), kinds: [state.animation],
                                     slow: true)
            return ResolvedArt(artwork: art, source: .recipe)
        }
        // Switched to another sheet pet: the sprite pack belongs to the first one.
        if pet.id != attributes.petID { return resolve(petID: pet.id, channel: .auto, embedded: nil) }
        return resolve(attributes)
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
