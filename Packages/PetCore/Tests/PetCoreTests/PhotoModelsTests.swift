import Testing
@testable import PetCore

struct PhotoModelsTests {
    @Test(arguments: PhotoModels.ids)
    func everyModelHasEveryPose(id: String) throws {
        let pet = PhotoModels.defaults(id)
        let art = try #require(PhotoModels.artwork(pet))
        let idle = art.clips[.idle]?.frames ?? []
        for kind in PetAnimationKind.allCases {
            let clip = try #require(art.clips[kind], "\(id): \(kind) missing")
            #expect(clip.frames.allSatisfy { $0.opaqueBounds != nil }, "\(id): \(kind) empty frame")
            if kind != .idle, kind != .blink { #expect(Set(clip.frames) != Set(idle), "\(id): \(kind) is idle") }
        }
        #expect(art.palette.count == 16)
    }

    @Test func everyAnimalHasAModel() {
        for animal in PhotoAnimal.allCases {
            #expect(PhotoModels.ids.contains(PhotoModels.model(for: animal)), "\(animal)")
        }
        #expect(PhotoModels.model(for: .smallDog, breed: BreedLook.table["chihuahua"]) == "dog_small_erect")
        #expect(PhotoModels.model(for: .mediumDog, breed: BreedLook.table["beagle"]) == "dog_medium_long")
        #expect(PhotoModels.model(for: .largeDog, breed: BreedLook.table["retriever"]) == "dog_large_floppy")
    }

    @Test func coloursComeFromThePhoto() {
        let look = PhotoLook.Analysis(fur: 0x202020, secondary: 0xFFFFFF, pattern: .patch)
        let pet = PhotoModels.pet(animal: .cat, analysis: look)
        #expect(pet.fur == 0x202020)
        #expect(pet.patch == 0xFFFFFF)
        #expect(pet.spots == .body)
        let palette = PhotoModels.palette(pet)
        #expect(palette[2] == RGBA(hex: 0x202020FF))
        #expect(palette[9] == RGBA(hex: 0xFFFFFFFF))
        #expect(palette[8] == RGBA(hex: 0x202020FF), "no head spot")
    }

    @Test func stripesFollowThePet() throws {
        var pet = PhotoModels.defaults("cat")
        pet.spots = .stripes
        let sheet = try #require(PhotoModels.sheet(pet))
        let sit = try #require(sheet.frames["sit"])
        #expect(sit.pixels.contains(UInt8(PhotoModels.Slot.bodyPatch)))
        #expect(!sit.pixels.contains(UInt8(PhotoModels.Slot.headPatch)))
    }

    @Test func packedFramesDecode() throws {
        let sheet = try #require(BuiltInArt.photoModel("dog_medium_floppy"))
        let sit = try #require(sheet.frames["sit"]), blink = try #require(sheet.frames["blink"])
        #expect(sit.pixels.count == 32 * 32)
        #expect(sit != blink)
        // Differences only around the eyes.
        let changed = zip(sit.pixels, blink.pixels).filter { $0 != $1 }.count
        #expect(changed > 0 && changed < 40)
    }
}
