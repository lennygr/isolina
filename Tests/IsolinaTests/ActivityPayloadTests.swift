import Foundation
import PetCore
import Testing

/// Live Activity data (static + dynamic) must stay under 4 KB, also when the
/// sprite pack travels inside the attributes (channel b).
@Suite("Live Activity payload")
struct ActivityPayloadTests {
    /// Packs carry the 1 fps clips (as the app sends them).
    let art = BuiltInPets.artwork(id: "nuvola", fast: false)!

    func worstCaseAttributes() throws -> PetActivityAttributes {
        let pack = try SpriteCodec.encodeFitting(art)
        return PetActivityAttributes(petID: UUID().uuidString, petName: "Nuvolina Pasticcina della Luna",
                                     petVersion: 999, startedAt: .now, channel: .embedded, art: pack,
                                     showsDiagnostics: true)
    }

    @Test func payloadFitsInFourKilobytes() throws {
        let attributes = try worstCaseAttributes()
        let state = PetActivityAttributes.ContentState(animation: .stretch, mode: .still, epoch: .now)
        let attributesSize = try JSONEncoder().encode(attributes).count
        let stateSize = try JSONEncoder().encode(state).count
        print("attributes \(attributesSize) B + state \(stateSize) B")
        #expect(attributesSize + stateSize <= 4096, "\(attributesSize) + \(stateSize) bytes")
    }

    /// A rig pet switched in with an update, in an activity that carries
    /// Nuvola's pack: the recipe travels in the state, still under 4 KB.
    @Test func recipeStateFitsInFourKilobytes() throws {
        let attributes = try worstCaseAttributes()
        var recipe = try #require(StarterPets.recipe(id: "scintilla"))
        recipe.name = ""
        recipe.accessories = PetAccessory.allCases
        let name = PetLibrary.cleanName(String(repeating: "👩‍👩‍👧‍👦", count: 30))
        let pet = PetPayload(id: "custom-ffffffff", name: name, style: .claySticker, recipe: recipe)
        let state = PetActivityAttributes.ContentState(animation: .stretch, mode: .still, epoch: .now, pet: pet)
        let attributesSize = try JSONEncoder().encode(attributes).count
        let stateSize = try JSONEncoder().encode(state).count
        print("attributes \(attributesSize) B + recipe state \(stateSize) B")
        #expect(attributesSize + stateSize <= 4096, "\(attributesSize) + \(stateSize) bytes")
        let decoded = try JSONDecoder().decode(PetActivityAttributes.ContentState.self,
                                               from: JSONEncoder().encode(state))
        #expect(decoded.pet == pet)
    }

    @Test func attributesRoundTrip() throws {
        let attributes = try worstCaseAttributes()
        let data = try JSONEncoder().encode(attributes)
        let decoded = try JSONDecoder().decode(PetActivityAttributes.self, from: data)
        #expect(decoded.art == attributes.art)
        #expect(decoded.petName == attributes.petName)
    }

    @Test func embeddedChannelDrawsThePack() throws {
        let attributes = try worstCaseAttributes()
        let resolved = PetArtResolver.resolve(attributes)
        #expect(resolved.source == .embedded)
        #expect(resolved.artwork.clip(.idle).frames == art.clip(.idle).frames)
    }

    @Test func recipeStateDrawsTheRigPet() throws {
        let attributes = try worstCaseAttributes()
        let recipe = try #require(StarterPets.recipe(id: "mochi"))
        let pet = PetPayload(id: "mochi", name: "Mochi", style: .softPastel, recipe: recipe)
        let state = PetActivityAttributes.ContentState(animation: .dance, mode: .timer, epoch: .now, pet: pet)
        let resolved = PetArtResolver.resolve(attributes, state: state)
        #expect(resolved.source == .recipe)
        #expect(resolved.artwork.clip(.dance) == PetRig.artwork(recipe).clip(.dance))
    }

    @Test func builtInPetsNeedNoData() {
        let resolved = PetArtResolver.resolve(petID: "nuvola", channel: .auto, embedded: nil)
        #expect(resolved.source == .builtIn)
        let missing = PetArtResolver.resolve(petID: "unknown", channel: .embedded, embedded: nil)
        #expect(missing.source == .placeholder)
    }
}
