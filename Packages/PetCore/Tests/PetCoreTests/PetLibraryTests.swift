import Foundation
import Testing
@testable import PetCore

@Suite("Pet library")
struct PetLibraryTests {
    func sample() -> PetLibrary.CustomPet {
        var r = StarterPets.recipe(id: "miele")!
        r.name = "  Fragolina dei Biscotti al Burro  "
        r.accessories = PetAccessory.allCases
        return PetLibrary.CustomPet(id: "custom-test", recipe: r, created: Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func roundTripsThroughJSON() throws {
        var lib = PetLibrary()
        lib.save(sample())
        lib.setFavorite("miele", true)
        lib.setStyle(.claySticker, for: "custom-test")
        let back = try PetLibrary.decoded(from: lib.encoded())
        #expect(back == lib)
        #expect(back.custom[0].recipe.name == "Fragolina dei Biscot")
        #expect(back.style(of: "custom-test") == .claySticker)
        #expect(back.style(of: "nuvola") == .pixelKawaii)
    }

    @Test func namesAreCappedInBytesToo() {
        let family = "👩‍👩‍👧‍👦"  // one character, 25 bytes
        #expect(PetLibrary.cleanName(String(repeating: family, count: 5)) == family + family)
        #expect(PetLibrary.cleanName("  Mochi ") == "Mochi")
    }

    @Test func entriesListBuiltInThenCustom() {
        var lib = PetLibrary()
        lib.save(sample())
        lib.setFavorite("custom-test", true)
        let entries = lib.entries
        #expect(entries.count == BuiltInPets.all.count + 1)
        #expect(entries.first?.id == "nuvola")
        #expect(entries.first?.recipe == nil)
        #expect(entries.last?.isCustom == true && entries.last?.isFavorite == true)
        #expect(lib.artwork(id: "custom-test")?.clips.count == PetAnimationKind.allCases.count)
        #expect(lib.recipe(id: "pallino")?.species == .penguin)
        lib.delete(id: "custom-test")
        #expect(lib.entry(id: "custom-test") == nil && lib.favorites.isEmpty)
    }

    /// Files from older versions, or with parts this version does not know yet, still open.
    @Test func toleratesMissingKeys() throws {
        let json = #"{"custom":[{"id":"custom-a","created":"2026-12-01T10:00:00Z","recipe":{"n":"Bo","s":"bear","k":{"f":16777215}}}]}"#
        let lib = try PetLibrary.decoded(from: Data(json.utf8))
        let r = try #require(lib.custom.first?.recipe)
        #expect(r.name == "Bo" && r.species == .bear && r.ears == .cat && r.colors.fur == 0xFFFFFF)
        #expect(r.colors.eye == PetColors().eye && lib.favorites.isEmpty)
    }
}
