import Foundation
import Testing
@testable import PetCore

/// "Pixel from the photo", chibi version: proportions, palette, clean-up, eyes.
@Suite("Chibi pixelizer")
struct ChibiPixelizerTests {
    static let tabby = PhotoPetTests.tabby
    /// The synthetic tabby's eyes (head centred at 150, 100).
    static let pose = PhotoPose(eyes: [PhotoPoint(x: 125, y: 95), PhotoPoint(x: 175, y: 95)])!

    @Test(arguments: PixelizeOptions.variants(round: 0) + PixelizeOptions.variants(round: 1))
    func cleanDrawing(options: PixelizeOptions) throws {
        let pet = try #require(ChibiPixelizer.pixelate(Self.tabby, species: .cat, pose: Self.pose, options: options))
        let sprite = try #require(pet.sprite)
        // 4 bits per pixel: outline + photo colours + eye, shine, blush.
        #expect(pet.colors.count <= 15)
        #expect(pet.eyes.count == 2 && pet.eyeWidth == 2 && pet.eyeHeight == 3)
        // The outline: a dark tone of the fur, never black.
        let outline = RGBA(hex: pet.colors[0] << 8 | 0xFF), fur = RGBA(hex: pet.colors[1] << 8 | 0xFF)
        let luma = { (c: RGBA) in 0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b) }
        #expect(luma(outline) > 25 && luma(outline) < luma(fur) - 40)
        // Every drawn pixel touches the outline or the drawing: no holes, no lone pixels.
        let box = try #require(sprite.opaqueBounds)
        #expect(box.width <= options.side + 2 && box.height <= options.side + 2)
        for y in 1..<31 {
            for x in 1..<31 where sprite[x, y] == 0 {
                let around = [sprite[x - 1, y], sprite[x + 1, y], sprite[x, y - 1], sprite[x, y + 1]]
                #expect(around.contains(0), "hole at \(x),\(y)")
            }
        }
        // It still makes all 11 animations.
        #expect(PixelPetRig.artwork(pet).availableAnimations == PetAnimationKind.allCases)
    }

    /// Chibi: with the pose the head takes more of the drawing than without the warp.
    @Test func headGrows() throws {
        let plain = try #require(ChibiPixelizer.pixelate(Self.tabby, species: .cat, pose: Self.pose,
                                                         options: PixelizeOptions(headScale: 1, bodyScale: 1)))
        let chibi = try #require(ChibiPixelizer.pixelate(Self.tabby, species: .cat, pose: Self.pose))
        let eyesShare = { (p: PixelPet) -> Double in
            let box = p.sprite!.opaqueBounds!
            return Double(p.eyes[0].y - box.y) / Double(box.height)
        }
        // The eyes sit lower in the drawing: a bigger head above them, a shorter body below.
        #expect(eyesShare(chibi) >= eyesShare(plain))
    }

    @Test func variantsDiffer() throws {
        let drawings = try PixelizeOptions.variants(round: 0).map {
            try #require(ChibiPixelizer.pixelate(Self.tabby, species: .cat, pose: Self.pose, options: $0)).data
        }
        #expect(Set(drawings).count == drawings.count)
        #expect(PixelizeOptions.variants(round: 1) != PixelizeOptions.variants(round: 2))
    }

    /// Blue eyes in the photo stay blue.
    @Test func blueEyesStayBlue() throws {
        var img = Self.tabby
        for e in Self.pose.eyes {
            for dy in -5...5 {
                for dx in -5...5 { img[Int(e.x) + dx, Int(e.y) + dy] = RGBA(r: 80, g: 150, b: 230) }
            }
        }
        let pet = try #require(ChibiPixelizer.pixelate(img, species: .cat, pose: Self.pose))
        let eye = RGBA(hex: pet.colors[Int(pet.eye) - 1] << 8 | 0xFF)
        #expect(eye.b > eye.r + 30)
    }

    /// "Improve the poses": a photo from the side becomes the run pose.
    @Test func extraPosesTravelWithThePet() throws {
        var pet = try #require(ChibiPixelizer.pixelate(Self.tabby, species: .cat, pose: Self.pose))
        let side = try #require(ChibiPixelizer.pose(PhotoPetTests.black, of: pet, pose: nil, closedEyes: false))
        let lying = try #require(ChibiPixelizer.pose(PhotoPetTests.black, of: pet, pose: nil, closedEyes: true))
        pet.setPose("run", side)
        pet.setPose("sleep", lying)
        let decoded = try JSONDecoder().decode(PixelPet.self, from: JSONEncoder().encode(pet))
        #expect(decoded == pet && decoded.pose("run") == side)
        #expect(Int(side.pixels.max() ?? 0) <= pet.colors.count)
        let art = PixelPetRig.artwork(decoded)
        #expect(art.clip(.sleep).frames[0].pixels.contains(where: { $0 != 0 }))
        #expect(art.clip(.run).frames != PixelPetRig.artwork(try #require(ChibiPixelizer.pixelate(
            Self.tabby, species: .cat, pose: Self.pose))).clip(.run).frames)
        #expect(try JSONEncoder().encode(decoded).count < 2400)
    }
}

extension PixelizeOptions: CustomTestStringConvertible {
    public var testDescription: String { "\(colors) colours, head \(headScale), side \(side)" }
}

/// "Look-alike": a dachshund gets a long body and long ears, a bulldog droopy cheeks.
@Suite("Breed look")
struct BreedLookTests {
    @Test func breedsPickTheirParts() throws {
        let dog = try #require(StarterPets.recipes.first { $0.recipe.species == .dog }?.recipe)
        let dachshund = try #require(BreedLook.best([("dog", 0.9), ("dachshund", 0.6), ("beagle", 0.3)]))
        #expect(dachshund.label == "dachshund")
        let long = BreedLook.apply(dachshund.parts, to: dog)
        #expect(long.body == .long && long.ears == .lop)
        let bulldog = BreedLook.apply(try #require(BreedLook.best([("bulldog", 0.5)])).parts, to: dog)
        #expect(bulldog.cheeks == .jowls && bulldog.mouth == .wide)
        #expect(BreedLook.best([("dog", 0.9), ("pug", 0.1)]) == nil)
        // The new parts draw: every animation, and they change the drawing.
        for recipe in [long, bulldog] {
            #expect(Set(PetRig.artwork(recipe).availableAnimations) == Set(PetAnimationKind.allCases))
        }
        #expect(PetRig.draw(long, RigPose()) != PetRig.draw(dog, RigPose()))
    }
}

/// "Touch up": paint, mirror, eyes and accessories change the drawing and
/// still fit the Live Activity.
@Suite("Pixel pet touch up")
struct PixelPetEditingTests {
    static func pet() throws -> PixelPet {
        try #require(ChibiPixelizer.pixelate(ChibiPixelizerTests.tabby, species: .cat, pose: ChibiPixelizerTests.pose,
                                             options: PixelizeOptions()))
    }

    @Test func editsShowAndTravel() throws {
        let original = try Self.pet()
        var pet = original
        pet.paint(x: 0, y: 0, index: PixelPet.fur)
        #expect(pet.sprite?[0, 0] == PixelPet.fur)
        pet.paint(x: 0, y: 0, index: 0)
        #expect(pet.sprite == original.sprite)
        pet.mirror()
        pet.mirror()
        #expect(pet.sprite == original.sprite && pet.eyes == original.eyes.sorted { $0.x < $1.x })
        pet.moveEyes(dx: 1, dy: -1)
        #expect(pet.eyes.first?.x == (original.eyes.map(\.x).min() ?? 0) + 1)
        let plain = PixelPetRig.artwork(pet).clip(.idle).frames[0]
        for accessory in PixelPet.wearable {
            var dressed = pet
            dressed.toggle(accessory)
            #expect(PixelPetRig.artwork(dressed).clip(.idle).frames[0] != plain, "\(accessory)")
            dressed.toggle(accessory)
            #expect(dressed.accessories == nil)
        }
        PixelPet.wearable.forEach { pet.toggle($0) }
        let bytes = try JSONEncoder().encode(pet).count
        #expect(bytes < 1500)
    }
}

/// The photo's warnings: small, blurred, dark.
@Suite("Photo quality")
struct PhotoQualityTests {
    /// A furry square: noise on a mid tone (sharp), `side` pixels wide.
    static func fur(side: Int, base: Int = 150, blur: Bool = false) -> RGBAImage {
        var img = RGBAImage(width: side + 20, height: side + 20)
        var rng = SplitMix64(seed: 3)
        for y in 10..<(side + 10) {
            for x in 10..<(side + 10) {
                let n = blur ? 0 : Int(rng.next() % 61) - 30
                let v = UInt8(max(0, min(255, base + n)))
                img[x, y] = RGBA(r: v, g: v, b: v, a: 255)
            }
        }
        return img
    }

    @Test func warnings() {
        #expect(PhotoQuality.check(Self.fur(side: 300)) == [])
        #expect(PhotoQuality.check(Self.fur(side: 100)).contains(.small))
        #expect(PhotoQuality.check(Self.fur(side: 300, blur: true)) == [.blurred])
        #expect(PhotoQuality.check(Self.fur(side: 300, base: 30)).contains(.dark))
    }
}
