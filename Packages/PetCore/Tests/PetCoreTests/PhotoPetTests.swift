import Foundation
import Testing
@testable import PetCore

/// Pets from a photo, on synthetic cut-out "photos" (Vision does the cut-out
/// on the phone): a ginger tabby with a cream belly and a black cat.
@Suite("Pets from a photo")
struct PhotoPetTests {
    static func cat(striped: Bool, base: RGBA, stripe: RGBA, belly: RGBA?) -> RGBAImage {
        let w = 300, h = 300
        var img = RGBAImage(width: w, height: h)
        for y in 0..<h {
            for x in 0..<w {
                let dxb = Double(x - 150) / 95, dyb = Double(y - 200) / 85
                let dxh = Double(x - 150) / 70, dyh = Double(y - 100) / 60
                let inBody = dxb * dxb + dyb * dyb <= 1
                let inHead = dxh * dxh + dyh * dyh <= 1
                let earL = y >= 30 && y <= 70 && abs(Double(x - 100)) <= Double(y - 30) * 0.6
                let earR = y >= 30 && y <= 70 && abs(Double(x - 200)) <= Double(y - 30) * 0.6
                guard inBody || inHead || earL || earR else { continue }
                let inBelly = belly != nil && inBody && abs(x - 150) < 40 && y > 190
                var c = base
                if striped && (y / 14) % 2 == 0 && !inBelly { c = stripe }
                if let belly, inBelly { c = belly }
                let n = UInt8((x * 7 + y * 13) % 9)
                c.r -= min(c.r, n)
                c.g -= min(c.g, n)
                img[x, y] = c
            }
        }
        return img
    }

    static let tabby = cat(striped: true, base: RGBA(r: 236, g: 140, b: 60), stripe: RGBA(r: 170, g: 80, b: 30),
                           belly: RGBA(r: 245, g: 235, b: 220))
    static let black = cat(striped: false, base: RGBA(r: 30, g: 30, b: 34), stripe: RGBA(r: 30, g: 30, b: 34),
                           belly: nil)

    /// The Live Activity (`slow`): lively clips at 2 fps with 4 of their
    /// frames, no pose held for a whole second; calm clips do not change.
    @Test func slowClipsKeepTheMoves() throws {
        let pet = try #require(PhotoPixelizer.pixelate(Self.tabby, species: .cat))
        let art = PixelPetRig.artwork(pet), slow = PixelPetRig.artwork(pet, slow: true)
        for kind in PetAnimationKind.allCases {
            let fast = try #require(art.clips[kind]), clip = try #require(slow.clips[kind])
            guard fast.fps == TimerMaskSchedule.fastRate else {
                #expect(clip == fast, "\(kind)")
                continue
            }
            #expect(clip.fps == TimerMaskSchedule.islandFastRate && clip.frames.count == 4, "\(kind)")
            #expect(clip.frames == PixelPetRig.slowFrames(kind).map { fast.frames[$0] }, "\(kind)")
            #expect(TimerMaskSchedule.isFastAnimatable(frames: 4, rate: clip.fps))
            #expect((0..<4).allSatisfy { clip.frames[$0] != clip.frames[($0 + 1) % 4] }, "\(kind)")
        }
    }

    @Test("Pixelize: a small drawing with two eyes, all 11 animations", arguments: [false, true])
    func pixelize(blackCat: Bool) throws {
        let pet = try #require(PhotoPixelizer.pixelate(blackCat ? Self.black : Self.tabby, species: .cat))
        #expect(pet.eyes.count == 2)
        let sprite = try #require(pet.sprite)
        #expect(sprite.width == 32 && sprite.height == 32)
        let art = PixelPetRig.artwork(pet)
        #expect(Set(art.clips.keys) == Set(PetAnimationKind.allCases))
        for clip in art.clips.values {
            #expect(!clip.frames.isEmpty)
            #expect(clip.frames.allSatisfy { $0.width == 32 && $0.height == 32 })
            // The widget's memory budget: calm clips at 1 fps (at most 10
            // frames), lively ones at 4 fps with 8 frames, like rig pets.
            if clip.fps == 1 {
                #expect(clip.frames.count <= 10 && TimerMaskSchedule.isAnimatable(cycle: clip.frames.count)
                    || clip.frames.count == 1)
            } else {
                #expect(clip.fps == TimerMaskSchedule.fastRate && clip.frames.count == 8)
            }
        }
        #expect(art.clips[.idle]?.fps == 1)
        #expect(art.clips[.sleep]?.fps == 1)
        #expect(art.clips[.run]?.fps == TimerMaskSchedule.fastRate)
    }

    @Test("A photo pet is small: it travels inside the Live Activity")
    func photoPetIsSmall() throws {
        for img in [Self.tabby, Self.black] {
            let pet = try #require(PhotoPixelizer.pixelate(img, species: .cat))
            let json = try JSONEncoder().encode(pet)
            // The whole activity (attributes + state) must stay under 4 KB:
            // see `IsolinaTests` for the full payload.
            #expect(json.count < 1500, "\(json.count) bytes")
            let back = try JSONDecoder().decode(PixelPet.self, from: json)
            #expect(back == pet)
            #expect(back.sprite != nil)
        }
        // A drawing that does not compress is packed two pixels per byte.
        let size = PixelPetRig.frameSize
        var noisy = PixelSprite(width: size.width, height: size.height)
        for y in 0..<size.height {
            for x in 0..<size.width { noisy[x, y] = UInt8(1 + (x + y * 3) % 8) }
        }
        let pet = PixelPet(species: .cat, colors: Array(repeating: 0xFFFFFF, count: 8), sprite: noisy,
                           eyes: [PixelPoint(x: 10, y: 12), PixelPoint(x: 19, y: 12)], eyeWidth: 2)
        #expect(pet.data.count == 1 + size.width * size.height / 2)
        #expect(pet.sprite == noisy)
        #expect(try JSONEncoder().encode(pet).count < 900)
    }

    @Test("Look-alike: a ginger tabby gives a striped ginger kitten")
    func lookAlike() throws {
        let look = try #require(PhotoLook.analyze(Self.tabby))
        #expect(look.pattern == .stripes)
        let fur = look.fur
        #expect(fur >> 16 & 0xFF > fur & 0xFF, "ginger: more red than blue")
        let recipe = PhotoLook.recipe(species: .cat, analysis: look, name: "Micio")
        #expect(recipe.species == .cat)
        #expect(recipe.name == "Micio")
        #expect(recipe.pattern == .stripes)
        #expect(recipe.accessories.isEmpty)
        let plain = try #require(PhotoLook.analyze(Self.black))
        #expect(plain.pattern == .plain)
        #expect(PhotoLook.species(visionLabel: "Cat") == .cat)
        #expect(PhotoLook.species(visionLabel: "Dog") == .dog)
        #expect(PhotoLook.species(visionLabel: nil) == nil)
    }

    @Test("The library keeps a photo pet and draws it from its pixels")
    func library() throws {
        let pixel = try #require(PhotoPixelizer.pixelate(Self.tabby, species: .cat))
        var library = PetLibrary()
        let recipe = PhotoLook.recipe(species: .cat, analysis: try #require(PhotoLook.analyze(Self.tabby)),
                                      name: "Micio")
        let pet = PetLibrary.CustomPet(id: "custom-photo", recipe: recipe, pixel: pixel)
        library.save(pet)
        let back = try PetLibrary.decoded(from: library.encoded())
        #expect(back.custom.first?.pixel == pixel)
        let entry = try #require(back.entry(id: "custom-photo"))
        #expect(entry.pixel == pixel)
        #expect(entry.name == "Micio")
        let art = try #require(back.artwork(id: "custom-photo"))
        #expect(art.frameSize == PixelPetRig.frameSize)
        // Damaged pixels: the look-alike recipe is drawn instead.
        var broken = pet
        broken.pixel?.data = Data([0xFF])
        library.save(broken)
        #expect(library.artwork(id: "custom-photo")?.frameSize == PetRig.artwork(recipe).frameSize)
        // Libraries saved before photo pets still open.
        let old = #"{"custom":[{"id":"custom-x","created":"2026-01-01T00:00:00Z","recipe":\#(String(decoding: try JSONEncoder().encode(recipe), as: UTF8.self))}],"favorites":[],"styles":{},"version":1}"#
        let decoded = try PetLibrary.decoded(from: Data(old.utf8))
        #expect(decoded.custom.first?.pixel == nil)
    }
}
