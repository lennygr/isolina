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

    /// A pet from a photo travels in the state as its drawing at rest: even
    /// one that does not compress at all stays under 4 KB, with Nuvola's pack
    /// in the attributes and the look-alike recipe too.
    @Test func photoPetStateFitsInFourKilobytes() throws {
        let attributes = try worstCaseAttributes()
        let size = PixelPetRig.frameSize
        let colors: [UInt32] = [0x3A2A4C, 0xF4A261, 0xE76F51, 0x2A9D8F, 0xE9C46A, 0x3A2A4C, 0xFFFFFF, 0xFF8FB1]
        var noisy = PixelSprite(width: size.width, height: size.height)
        for y in 0..<size.height {
            for x in 0..<size.width { noisy[x, y] = UInt8(1 + (x + y * 3) % colors.count) }
        }
        let pixel = PixelPet(species: .cat, colors: colors, sprite: noisy,
                             eyes: [PixelPoint(x: 10, y: 12), PixelPoint(x: 19, y: 12)], eyeWidth: 2)
        var recipe = try #require(StarterPets.recipe(id: "scintilla"))
        recipe.name = ""
        let name = PetLibrary.cleanName(String(repeating: "👩‍👩‍👧‍👦", count: 30))
        let pet = PetPayload(id: "custom-ffffffff", name: name, style: .claySticker, recipe: recipe, pixel: pixel)
        // With the day's activity, clothes and routine the widgets read without the App Group.
        let state = PetActivityAttributes.ContentState(animation: .stretch, mode: .still, epoch: .now, pet: pet,
                                                       activity: .sleeping, wear: Array(DayWear.allCases.prefix(3)),
                                                       routine: WidgetRoutine.pack(.standard, on: true))
        let attributesSize = try JSONEncoder().encode(attributes).count
        let stateSize = try JSONEncoder().encode(state).count
        print("attributes \(attributesSize) B + photo pet state \(stateSize) B")
        #expect(attributesSize + stateSize <= 4096, "\(attributesSize) + \(stateSize) bytes")
        let decoded = try JSONDecoder().decode(PetActivityAttributes.ContentState.self,
                                               from: JSONEncoder().encode(state))
        #expect(decoded.pet == pet)
        // The widget draws the photo pet, not the look-alike recipe (undressed, to compare).
        var plain = decoded
        plain.activity = nil
        plain.wear = nil
        let resolved = PetArtResolver.resolve(attributes, state: plain)
        #expect(resolved.artwork.frameSize == PixelPetRig.frameSize)
        #expect(resolved.artwork.clip(.idle) == PixelPetRig.artwork(pixel).clip(.idle))
    }

    /// Achille and Leo are built in: only their id and name travel, under 4 KB
    /// with Nuvola's pack in the attributes, and the widget draws their sheet.
    @Test(arguments: BuiltInPets.houseDogs.map(\.id))
    func houseDogsFitInFourKilobytes(id: String) throws {
        let attributes = try worstCaseAttributes()
        let dog = try #require(BuiltInPets.definition(id: id))
        let pet = PetPayload(id: dog.id, name: dog.name, style: .claySticker)
        let state = PetActivityAttributes.ContentState(animation: .happy, mode: .timer, epoch: .now, pet: pet)
        let attributesSize = try JSONEncoder().encode(attributes).count
        let stateSize = try JSONEncoder().encode(state).count
        print("attributes \(attributesSize) B + \(dog.name) state \(stateSize) B")
        #expect(attributesSize + stateSize <= 4096, "\(attributesSize) + \(stateSize) bytes")
        let resolved = PetArtResolver.resolve(attributes, state: state)
        // Their hand-drawn sheet, whatever the art channel (the pixel drawing is the fallback).
        #expect(resolved.artwork.clip(.happy) == BuiltInPets.artwork(id: dog.id, slow: true)?.clip(.happy))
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
        #expect(resolved.artwork.clip(.dance) == PetRig.artwork(recipe, slow: true).clip(.dance))
        #expect(resolved.artwork.clip(.dance).fps == TimerMaskSchedule.islandFastRate)
    }

    @Test func builtInPetsNeedNoData() {
        let resolved = PetArtResolver.resolve(petID: "nuvola", channel: .auto, embedded: nil)
        #expect(resolved.source == .builtIn)
        let missing = PetArtResolver.resolve(petID: "unknown", channel: .embedded, embedded: nil)
        #expect(missing.source == .placeholder)
    }
}
