import Testing
@testable import PetCore

struct LibraryCategoryTests {
    @Test func everyPetHasItsCategory() {
        let library = PetLibrary()
        func first(_ id: String) -> LibraryCategory? {
            library.entry(id: id).flatMap { LibraryCategory.of($0).first }
        }
        #expect(first("gallery-bao") == .dogsCats && first("gallery-luna") == .dogsCats)
        #expect(first("miele") == .dogsCats && first("biscotto") == .dogsCats)
        #expect(first("gallery-capi") == .cuddly && first("batuffolo") == .cuddly && first("pistacchio") == .cuddly)
        #expect(first("gallery-kitsu") == .fantasy && first("stellina") == .fantasy && first("bubu") == .fantasy)
        #expect(first("gallery-boba") == .food && first("mochi") == .food)
        #expect(first("nuvola") == .mine)
        // All twelve gallery pets are in the library, in one of the four gallery categories.
        let gallery = library.entries.filter { $0.id.hasPrefix("gallery-") }
        #expect(gallery.count == 12)
        #expect(gallery.allSatisfy { [.dogsCats, .cuddly, .fantasy, .food].contains(LibraryCategory.of($0).first) })
    }

    @Test func madeByMeAlsoGoesWithItsSpecies() {
        var library = PetLibrary()
        library.save(PetLibrary.CustomPet(id: "custom-x", recipe: PetRecipe(name: "Fufi", species: .dog)))
        let entry = library.entry(id: "custom-x")!
        #expect(LibraryCategory.of(entry) == [.created, .dogsCats])
        #expect(LibraryCategory.of(HouseDogs.achille.recipe.species) == .dogsCats)
    }

    /// The one-sheet lookup (widget memory) knows every gallery pet.
    @Test func gallerySheetLookupMatchesCatalog() {
        for pet in BuiltInArt.galleryCatalog {
            let one = BuiltInPets.gallerySheet(id: pet.id)
            #expect(one?.sheet.palette == pet.sheet.palette, "\(pet.id)")
            #expect(one?.sheet.frames == pet.sheet.frames, "\(pet.id)")
        }
        #expect(BuiltInPets.gallerySheet(id: "scintilla") == nil)
    }
}
