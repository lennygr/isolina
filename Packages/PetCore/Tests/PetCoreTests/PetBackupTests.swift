import Foundation
import Testing
@testable import PetCore

@Suite("Backup and export")
struct PetBackupTests {
    /// One pet of each kind: Pet Maker recipe, photo pixels, model + colours.
    static func pets() throws -> [PetLibrary.CustomPet] {
        var recipe = PetRecipe(name: "Fatto a mano", species: .bunny)
        recipe.accessories = [.bow]
        let maker = PetLibrary.CustomPet(id: "custom-maker", recipe: recipe)
        let pixel = try #require(PhotoPixelizer.pixelate(PhotoPetTests.tabby, species: .cat))
        let photo = PetLibrary.CustomPet(id: "custom-photo", recipe: PetRecipe(name: "Micio", species: .cat),
                                         pixel: pixel)
        let model = PetLibrary.CustomPet(
            id: "custom-model", recipe: PetRecipe(name: "Modellino", species: .dog),
            model: PhotoModelPet(model: "dog_medium_floppy", fur: 0xAA7744, belly: 0xFFEEDD, accent: 0xFFB0B0,
                                 patch: 0x332211, spots: .head, accessories: [.crown]))
        return [maker, photo, model]
    }

    @Test("Every pet kind goes through a .petpack without loss")
    func packRoundTrip() throws {
        for pet in try Self.pets() {
            let pack = PetPack(pet: pet, style: .claySticker)
            let back = try PetBackupCodec.decodePack(PetBackupCodec.encode(pack))
            #expect(back == pack)
            var library = PetLibrary()
            library.importPets([back.pet], styles: [back.pet.id: back.style], duplicates: .replace)
            #expect(library.custom == [pet])
            #expect(library.style(of: pet.id) == .claySticker)
            #expect(library.artwork(id: pet.id) != nil)
        }
    }

    @Test("A full backup restores identically")
    func backupRoundTrip() throws {
        var library = PetLibrary()
        for pet in try Self.pets() { library.save(pet) }
        library.setFavorite("custom-photo", true)
        library.setFavorite(BuiltInPets.nuvola.id, true)
        library.setStyle(.softPastel, for: "custom-model")
        library.setStyle(.claySticker, for: BuiltInPets.nuvola.id)
        library.added = ["custom-achille"]
        var backup = IsolinaBackup(library: library, activePetID: "custom-model")
        backup.settings = ["settings.walk": .bool(true), "settings.walkMode": .string("app")]
        backup.dayOptions = DayOptions()
        backup.places = [DayPlace(name: "Casa", kind: .home, latitude: 45, longitude: 9)]
        backup.diary = DayDiary()
        let back = try PetBackupCodec.decodeBackup(PetBackupCodec.encode(backup))
        #expect(back == backup)
        var restored = PetLibrary()
        restored.restore(back.library, duplicates: .replace)
        #expect(restored.custom == library.custom)
        #expect(restored.favorites == library.favorites)
        #expect(restored.styles == library.styles)
        #expect(restored.added.isSuperset(of: library.added))
    }

    @Test("Duplicates: replace or keep both")
    func duplicates() throws {
        let pet = try Self.pets()[0]
        var library = PetLibrary()
        library.save(pet)
        var changed = pet
        changed.recipe.name = "Nuovo"
        #expect(library.duplicates(of: [changed]).count == 1)
        var replaced = library
        replaced.importPets([changed], duplicates: .replace)
        #expect(replaced.custom.map(\.recipe.name) == ["Nuovo"])
        var both = library
        let ids = both.importPets([changed], duplicates: .keepBoth)
        #expect(both.custom.count == 2)
        #expect(ids[pet.id] != pet.id)
    }

    @Test("Damaged, foreign or newer files are rejected without a crash")
    func rejects() throws {
        #expect(throws: PetBackupError.notIsolina) { try PetBackupCodec.decodePack(Data("hello".utf8)) }
        #expect(throws: PetBackupError.notIsolina) { try PetBackupCodec.decodePack(Data("{}".utf8)) }
        #expect(throws: PetBackupError.notIsolina) {
            try PetBackupCodec.decodeBackup(Data(#"{"format":"isolina.petpack","version":1}"#.utf8))
        }
        #expect(throws: PetBackupError.newerVersion(9)) {
            try PetBackupCodec.decodePack(Data(#"{"format":"isolina.petpack","version":9}"#.utf8))
        }
        #expect(throws: PetBackupError.damaged) {
            try PetBackupCodec.decodePack(Data(#"{"format":"isolina.petpack","version":1,"pet":3}"#.utf8))
        }
        // Truncated file.
        let good = try PetBackupCodec.encode(PetPack(pet: Self.pets()[0], style: .pixelKawaii))
        #expect(throws: (any Error).self) { try PetBackupCodec.decodePack(good.prefix(good.count / 2)) }
        // Damaged drawing, unknown model, foreign id.
        var pets = try Self.pets()
        pets[1].pixel?.data = Data([7, 7, 7])
        pets[2].model?.model = "nope"
        pets[0].id = "gallery-bao"
        for pet in pets {
            let data = try PetBackupCodec.encode(PetPack(pet: pet, style: .pixelKawaii))
            #expect(throws: PetBackupError.invalidPet(pet.id)) { try PetBackupCodec.decodePack(data) }
        }
        #expect(throws: PetBackupError.tooBig) {
            try PetBackupCodec.decodePack(Data(count: PetBackupCodec.maxBytes + 1))
        }
    }
}
