import Foundation
import Testing
@testable import PetCore

/// Achille and Leo: drawn by hand as pets from a photo.
@Suite("House dogs")
struct HouseDogsTests {
    func pixel(_ id: String) throws -> PixelPet {
        try #require(HouseDogs.all.first { $0.id == id }?.pixel)
    }

    @Test(arguments: ["custom-achille", "custom-leo"])
    func drawingAndAnimations(id: String) throws {
        let pixel = try pixel(id)
        let sprite = try #require(pixel.sprite)
        #expect(sprite.width == 32 && sprite.height == 32)
        #expect(pixel.data.count <= 513)
        #expect(Set(PixelPetRig.artwork(pixel).clips.keys) == Set(PetAnimationKind.allCases))
        // The widget's budget: the clips of every pet from a photo (calm at
        // 1 fps with at most 10 frames, lively 4 frames at 2 fps in the island).
        let island = PixelPetRig.artwork(pixel, slow: true)
        #expect(Set(island.clips.keys) == Set(PetAnimationKind.allCases))
        for clip in island.clips.values {
            if clip.fps == 1 {
                #expect(clip.frames.count <= 10 && TimerMaskSchedule.isAnimatable(cycle: clip.frames.count)
                    || clip.frames.count == 1)
            } else {
                #expect(clip.fps == TimerMaskSchedule.islandFastRate && clip.frames.count == 4)
            }
        }
        // It travels inside the Live Activity (the whole payload: `IsolinaTests`).
        #expect(try JSONEncoder().encode(pixel).count < 1500)
    }

    /// Sparks, hearts, z's and food move inside the 32 px frame.
    @Test(arguments: ["custom-achille", "custom-leo"])
    func effectsStayInTheFrame(id: String) throws {
        let pixel = try pixel(id)
        var rig = PixelPetRig.Rig(base: try #require(pixel.sprite), pet: pixel,
                                  fx: PixelPetRig.Effects(first: UInt8(pixel.colors.count + 1)))
        var effects: [PixelRect] = []
        rig.effectTrace = { effects.append($0) }
        for kind in PetAnimationKind.allCases {
            _ = rig.calm(kind)
            _ = rig.lively(kind)
        }
        #expect(effects.count > 20)
        for r in effects {
            #expect(r.x >= 0 && r.y >= 0 && r.x + r.width <= 32 && r.y + r.height <= 32, "\(r)")
        }
    }

    /// Leo's tail reaches the right edge: both sparks of "happy" stay whole.
    @Test func leosSparksAreWhole() throws {
        let pixel = try pixel("custom-leo")
        let spark = UInt8(pixel.colors.count + 2)
        let frames = try #require(PixelPetRig.artwork(pixel).clips[.happy]).frames
        for i in 2...4 {
            #expect(frames[i].pixels.filter { $0 == spark }.count == 10, "frame \(i)")
        }
    }

    /// In the library they are drawn from their hand-drawn sheet, not from the photo drawing.
    @Test(arguments: ["custom-achille", "custom-leo"])
    func libraryUsesTheHandDrawnSheet(id: String) throws {
        var library = PetLibrary()
        library.addOnce(HouseDogs.all)
        let art = try #require(library.artwork(id: id))
        let hand = try #require(BuiltInPets.handDrawn(id: id))
        #expect(art == PetArtwork(handDrawn: hand.sheet, roles: hand.roles))
        #expect(art.roles == hand.roles && art.availableAnimations == PetAnimationKind.allCases)
    }

    /// They join the library once: never twice, never back once deleted.
    @Test func joinTheLibraryOnce() throws {
        var library = PetLibrary()
        let first = library.addOnce(HouseDogs.all), second = library.addOnce(HouseDogs.all)
        #expect(first && !second)
        #expect(Set(library.custom.map(\.id)) == ["custom-achille", "custom-leo"])
        library.delete(id: "custom-leo")
        var reread = try PetLibrary.decoded(from: library.encoded())
        let back = reread.addOnce(HouseDogs.all)
        #expect(!back)
        #expect(reread.custom.map(\.id) == ["custom-achille"])
        // A pet already there with the same id stays as it is.
        var mine = PetLibrary()
        var achille = HouseDogs.achille
        achille.recipe.name = "Achi"
        mine.save(achille)
        let added = mine.addOnce(HouseDogs.all)
        #expect(added)
        #expect(mine.custom.filter { $0.id == "custom-achille" }.map(\.recipe.name) == ["Achi"])
        #expect(mine.entries.contains { $0.id == "custom-leo" && $0.pixel != nil })
    }
}
