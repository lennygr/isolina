import Foundation
import Testing
@testable import PetCore

@Suite("Built-in art")
struct BuiltInArtTests {
    @Test(arguments: BuiltInPets.all)
    func everyClipIsAnimatable(pet: PetDefinition) throws {
        let art = try #require(BuiltInPets.artwork(id: pet.id))
        // Rig pets travel as recipes, not sprite packs: their palette may be larger.
        #expect(art.palette.count <= SpriteCodec.maxColors || StarterPets.recipe(id: pet.id) != nil)
        #expect(art.palette.first?.a == 0, "index 0 must be transparent")
        #expect(art.clips[.idle] != nil)
        for kind in art.availableAnimations {
            let clip = art.clip(kind)
            #expect(TimerMaskSchedule.isAnimatable(cycle: clip.cycleSeconds) || clip.cycleSeconds == 1,
                    "\(kind.rawValue) has \(clip.cycleSeconds) frames: cycles must be 2, 5 or 10")
            for frame in clip.frames {
                #expect(frame.width == art.frameSize.width && frame.height == art.frameSize.height)
                #expect(Int(frame.maxIndex) < art.palette.count)
                #expect(frame.opaqueBounds != nil, "empty frame in \(kind.rawValue)")
            }
            #expect(clip.face.x >= 0 && clip.face.y >= 0)
            #expect(clip.face.x + clip.face.width <= art.frameSize.width)
            #expect(clip.face.y + clip.face.height <= art.frameSize.height)
        }
        #expect(pet.animations == art.availableAnimations)
    }

    @Test(arguments: ["nuvola", "custom-achille", "custom-leo"])
    func sheetFramesAreAllDefined(id: String) throws {
        let sheet = try #require(BuiltInPets.handDrawn(id: id)).sheet
        #expect(Set(sheet.clips.keys) == Set(PetAnimationKind.allCases.map(\.rawValue)), "\(id): every animation drawn")
        for (name, clip) in sheet.clips {
            for step in clip.steps { #expect(sheet.frames[step] != nil, "\(name) uses missing frame \(step)") }
            #expect(PetBadgeKind(rawValue: clip.badge) != nil)
        }
        for (name, clip) in sheet.fastClips {
            for step in clip.steps { #expect(sheet.frames[step] != nil, "\(name) uses missing frame \(step)") }
            #expect(sheet.clips[name]?.face == clip.face && TimerMaskSchedule.isFastAnimatable(frames: clip.steps.count))
        }
    }

    /// Nuvola's calm clips play at 1 fps (widget memory), at 4 fps only with
    /// `calmFast`; sprite packs keep the 1 fps ones.
    @Test func nuvolaCalmClipsAreSlowByDefault() throws {
        let plain = try #require(BuiltInPets.artwork(id: "nuvola"))
        let fast = try #require(BuiltInPets.artwork(id: "nuvola", calmFast: true))
        let slow = try #require(BuiltInPets.artwork(id: "nuvola", fast: false, calmFast: true))
        for kind in [PetAnimationKind.idle, .blink, .sleep] {
            #expect(plain.clip(kind).fps == 1 && plain.clip(kind) == slow.clip(kind))
            #expect(fast.clip(kind).fps == TimerMaskSchedule.fastRate && fast.clip(kind).frames.count == 20)
        }
        #expect(fast.availableAnimations == plain.availableAnimations)
    }

    /// Hand-drawn pets play at the rates of every other pet: lively 8 steps at
    /// 4 fps (island: 4 of them at 2 fps), calm at 4 fps only with `calmFast`,
    /// tired and stretch at 1 fps.
    @Test(arguments: ["nuvola", "custom-achille", "custom-leo"])
    func handDrawnFrameRates(id: String) throws {
        let app = try #require(BuiltInPets.artwork(id: id))
        let island = try #require(BuiltInPets.artwork(id: id, slow: true))
        let calm = try #require(BuiltInPets.artwork(id: id, calmFast: true))
        let pack = try #require(BuiltInPets.artwork(id: id, fast: false))
        #expect(app.availableAnimations == PetAnimationKind.allCases)
        for kind in PetAnimationKind.allCases {
            #expect(pack.clip(kind).fps == 1, "\(id) \(kind)")
            if PetArtwork.livelyKinds.contains(kind) {
                #expect(app.clip(kind).fps == TimerMaskSchedule.fastRate && app.clip(kind).frames.count == 8, "\(id) \(kind)")
                #expect(island.clip(kind).fps == TimerMaskSchedule.islandFastRate && island.clip(kind).frames.count == 4,
                        "\(id) \(kind)")
            } else if PetArtwork.calmFastKinds.contains(kind) {
                #expect(app.clip(kind).fps == 1 && island.clip(kind).fps == 1, "\(id) \(kind)")
                #expect(calm.clip(kind).fps == TimerMaskSchedule.fastRate && calm.clip(kind).frames.count == 20,
                        "\(id) \(kind)")
            } else {
                #expect(app.clip(kind).fps == 1 && calm.clip(kind).fps == 1, "\(id) \(kind)")
            }
        }
        // The widget prepares only the clip shown.
        let one = try #require(BuiltInPets.artwork(id: id, slow: true, kinds: [.run]))
        #expect(one.availableAnimations == [.run] && one.clip(.run) == island.clip(.run))
    }

    @Test func badgesAnimateEverywhere() {
        for kind in PetBadgeKind.allCases {
            let frames = PetBadges.frames(kind)
            #expect(TimerMaskSchedule.isAnimatable(cycle: frames.count), "\(kind.rawValue): \(frames.count)")
            #expect(frames.allSatisfy { $0.opaqueBounds != nil })
        }
    }

    @Test func missingAnimationsFallBackToIdle() throws {
        let full = try #require(BuiltInPets.artwork(id: "nuvola"))
        let art = PetArtwork(palette: full.palette, frameSize: full.frameSize,
                             clips: [.idle: full.clip(.idle), .sleep: full.clip(.sleep)])
        #expect(art.clip(.dance).kind == .idle)
        #expect(art.clip(.sleep).kind == .sleep)
    }

    @Test func gridDecoderIgnoresUnknownSymbols() {
        let table = PixelGridDecoder.lookup(symbols: ".ab")
        let sprite = PixelGridDecoder.sprite(rows: ["ab?", "b"], size: PixelSize(width: 3, height: 2), table: table)
        #expect(sprite.pixels == [1, 2, 0, 2, 0, 0])
    }
}
