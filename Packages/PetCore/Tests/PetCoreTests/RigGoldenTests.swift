import Foundation
import Testing
@testable import PetCore

/// The Swift rig draws exactly the pixels of its prototype, `Tools/art/rig.py`
/// (hashes from `Tools/art/make_rig_goldens.py`).
@Suite("Rig goldens")
struct RigGoldenTests {
    static func fnv1a(_ chunks: [[UInt8]]) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for chunk in chunks {
            for b in chunk {
                h ^= UInt64(b)
                h = h &* 0x0000_0100_0000_01B3
            }
        }
        return h
    }

    static func clipSets(_ r: PetRecipe) -> [(suffix: String, poses: [PetAnimationKind: [RigPose]])] {
        [("", PetRig.poses(r)), ("@4", PetRig.fastPoses(r))]
    }

    @Test func palettesAndFramesMatchPrototype() {
        var checked = 0
        for (_, r) in StarterPets.recipes {
            let palette = PetRig.palette(r).flatMap { [$0.r, $0.g, $0.b, $0.a] }
            #expect(RigGoldens.frames["\(r.name)/palette"] == Self.fnv1a([palette]), "\(r.name) palette")
            checked += 1
            for set in Self.clipSets(r) {
                for (kind, poses) in set.poses {
                    let key = "\(r.name)/\(kind.rawValue)\(set.suffix)"
                    let hash = Self.fnv1a(poses.map { PetRig.draw(r, $0).pixels })
                    #expect(RigGoldens.frames[key] == hash, "\(key)")
                    checked += 1
                }
            }
        }
        #expect(checked == RigGoldens.frames.count)
    }

    @Test(arguments: PetRenderStyle.allCases)
    func stylesMatchPrototype(style: PetRenderStyle) {
        var checked = 0
        for (_, r) in StarterPets.recipes {
            let palette = PetRig.palette(r)
            for set in Self.clipSets(r) {
                for (kind, poses) in set.poses {
                    let key = "\(r.name)/\(kind.rawValue)\(set.suffix)/\(style.rawValue)"
                    let frame = PetStyleRenderer.render(PetRig.draw(r, poses[0]), palette: palette, style: style,
                                                        roles: .rig)
                    let scale = PetStyleRenderer.scale(style), margin = PetStyleRenderer.margin(style)
                    #expect(frame.width == 32 * scale + 2 * margin && frame.height == frame.width)
                    #expect(RigGoldens.styles[key] == Self.fnv1a([frame.rgba]), "\(key)")
                    checked += 1
                }
            }
        }
        #expect(checked * PetRenderStyle.allCases.count == RigGoldens.styles.count)
    }

    /// The island's face is cut out of the drawn frame (margin included).
    @Test func styledCropKeepsThePixels() throws {
        let art = PetRig.artwork(try #require(StarterPets.recipe(id: "scintilla")), kinds: [.idle])
        let clip = art.clip(.idle)
        let frame = PetStyleRenderer.render(clip.frames[0], palette: art.palette, style: .claySticker, roles: .rig)
        let rect = PixelRect(x: clip.face.x * 4, y: clip.face.y * 4, width: clip.face.width * 4 + 8,
                             height: clip.face.height * 4 + 8)
        let cut = frame.cropped(to: rect)
        #expect(cut.width == rect.width && cut.height == rect.height)
        for (x, y) in [(0, 0), (rect.width - 1, rect.height - 1), (rect.width / 2, rect.height / 2)] {
            let a = ((rect.y + y) * frame.width + rect.x + x) * 4, b = (y * cut.width + x) * 4
            #expect(Array(frame.rgba[a..<(a + 4)]) == Array(cut.rgba[b..<(b + 4)]))
        }
    }

    /// Clips play with the timer masks: 1 fps cycles of 2, 5 or 10 frames,
    /// 4 fps clips of 8, 20 or 40.
    @Test func starterArtworkIsAnimatable() {
        for (id, r) in StarterPets.recipes {
            let art = PetRig.artwork(r)
            #expect(art.availableAnimations == PetAnimationKind.allCases, "\(id)")
            for kind in PetAnimationKind.allCases {
                let clip = art.clip(kind)
                if clip.fps == 1 {
                    #expect(TimerMaskSchedule.isAnimatable(cycle: clip.frames.count), "\(id) \(kind)")
                } else {
                    #expect(clip.fps == TimerMaskSchedule.fastRate)
                    #expect(TimerMaskSchedule.isFastAnimatable(frames: clip.frames.count), "\(id) \(kind)")
                }
                let f = clip.face
                #expect(f.x >= 0 && f.y >= 0 && f.x + f.width <= 32 && f.y + f.height <= 32)
            }
            let slow = PetRig.artwork(r, fast: false)
            #expect(slow.clips.values.allSatisfy { $0.fps == 1 })
            let one = PetRig.artwork(r, kinds: [.love])
            #expect(Array(one.clips.keys) == [.love])
            // By default the calm clips play at 1 fps, the lively ones at 4.
            let smooth = PetRig.artwork(r, calmFast: true)
            for kind in PetAnimationKind.allCases {
                let calm = PetRig.calmKinds.contains(kind)
                if calm {
                    #expect(art.clip(kind) == slow.clip(kind), "\(id) \(kind)")
                    #expect(smooth.clip(kind).fps == TimerMaskSchedule.fastRate, "\(id) \(kind)")
                } else {
                    #expect(art.clip(kind) == smooth.clip(kind), "\(id) \(kind)")
                }
            }
        }
        #expect(PetRig.calmKinds == [.idle, .blink, .sleep, .tired, .stretch])
        #expect(!PetRig.calmFast(.pixelKawaii) && !PetRig.calmFast(.softPastel) && !PetRig.calmFast(.claySticker))
        #expect(PetRig.calmFast(.pixelKawaii, smooth: true) && PetRig.calmFast(.softPastel, smooth: true))
        #expect(!PetRig.calmFast(.claySticker, smooth: true))
    }

    /// The Live Activity (`slow`): every fast clip at 2 fps keeps half its
    /// frames, with no pose held for a whole second; calm clips do not change.
    @Test func slowArtworkKeepsTheMoves() {
        for (id, r) in StarterPets.recipes {
            let art = PetRig.artwork(r), slow = PetRig.artwork(r, slow: true)
            for kind in PetAnimationKind.allCases {
                let fast = art.clip(kind), clip = slow.clip(kind)
                guard fast.fps == TimerMaskSchedule.fastRate else {
                    #expect(clip == fast, "\(id) \(kind)")
                    continue
                }
                let n = clip.frames.count
                #expect(clip.fps == TimerMaskSchedule.islandFastRate, "\(id) \(kind)")
                let picks = kind == .wave ? [2, 3, 6, 7] : Array(0..<fast.frames.count / 2)
                #expect(clip.frames == picks.map { fast.frames[$0] }, "\(id) \(kind)")
                #expect(TimerMaskSchedule.isFastAnimatable(frames: n, rate: clip.fps), "\(id) \(kind)")
                #expect((0..<n).allSatisfy { clip.frames[$0] != clip.frames[($0 + 1) % n] }, "\(id) \(kind)")
            }
        }
    }

    /// A recipe is all the Live Activity needs: it must stay small.
    @Test func recipesAreSmall() throws {
        for (id, r) in StarterPets.recipes {
            let data = try JSONEncoder().encode(r)
            #expect(data.count < 400, "\(id): \(data.count) bytes")
            #expect(try JSONDecoder().decode(PetRecipe.self, from: data) == r)
        }
    }
}
