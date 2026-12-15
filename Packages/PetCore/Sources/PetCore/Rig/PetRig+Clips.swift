import Foundation

/// The animations of a rig pet: poses ported from `clips()` and
/// `clips_fast()` in `Tools/art/rig.py`.
extension PetRig {
    static let foodBySpecies: [PetSpecies: RigEffect.Glyph] = [
        .cat: .fish, .penguin: .fish, .bunny: .carrot, .hamster: .seed, .dog: .cookie, .bear: .cookie,
        .redPanda: .berry, .frog: .berry, .unicorn: .cookie, .dragon: .berry, .ghost: .cookie, .mochi: .berry,
    ]

    /// The food the pet eats, held in front of the chest.
    static func heldFood(_ r: PetRecipe) -> RigEffect {
        let food = foodBySpecies[r.species] ?? .cookie
        let width = foodGlyphs[food]?.first?.count ?? 4
        return RigEffect(food, 16 - width / 2, 18)
    }

    /// Two z's drifting up-right on a 5-frame loop.
    static func zDrift(_ i: Int) -> [RigEffect] {
        let path = [RigEffect(.zS, 23, 12), RigEffect(.zS, 25, 7), RigEffect(.zL, 26, 2), RigEffect(.zL, 27, 0)]
        return [i % 5, (i + 3) % 5].compactMap { $0 < path.count ? path[$0] : nil }
    }

    /// One pose per second; cycles of 2, 5 or 10 seconds (the timer masks).
    public static func poses(_ r: PetRecipe) -> [PetAnimationKind: [RigPose]] {
        let held = heldFood(r)
        let a = RigPose()
        let b = RigPose(squash: 1, tail: 1)
        let blink = RigPose(eyes: .closed)
        let twitch = RigPose(ears: .twitch, tail: 2)
        var out: [PetAnimationKind: [RigPose]] = [:]
        out[.idle] = [a, a, b, b, a, blink, a, b, b, twitch]
        out[.blink] = [a, a, b, b, blink]
        out[.sleep] = (0..<5).map { i in
            RigPose(headDY: 1, squash: i % 2, eyes: .closed, ears: .droop, tail: 1, fx: zDrift(i))
        }
        out[.eat] = [
            RigPose(mouth: .open, ears: .perk, paws: .hold, fx: [held]),
            RigPose(squash: 1, mouth: .chomp, ears: .perk, paws: .hold, fx: [held]),
            RigPose(mouth: .open, ears: .perk, paws: .hold, fx: [held]),
            RigPose(squash: 1, eyes: .happy, mouth: .chomp, ears: .perk, paws: .hold, fx: [held]),
            RigPose(eyes: .happy, mouth: .smile, fx: [RigEffect(.spark, 26, 12)]),
        ]
        out[.run] = [
            RigPose(dy: -1, ears: .perk, tail: 2, paws: .run1, fx: [RigEffect(.dust, 1, 28)]),
            RigPose(squash: 1, ears: .perk, paws: .run2, fx: [RigEffect(.dust, 28, 28), RigEffect(.sweat, 26, 6)]),
        ]
        out[.happy] = [
            RigPose(eyes: .happy, mouth: .open, tail: 1, fx: [RigEffect(.spark, 1, 12), RigEffect(.sparkL, 26, 9)]),
            RigPose(dy: -2, eyes: .happy, mouth: .open, paws: .up,
                    fx: [RigEffect(.sparkL, 0, 8), RigEffect(.spark, 27, 14)]),
        ]
        out[.love] = [
            RigPose(eyes: .happy, paws: .hold, fx: [RigEffect(.heart, 2, 14)]),
            RigPose(headDX: -1, eyes: .happy, paws: .hold, fx: [RigEffect(.heart, 2, 10), RigEffect(.heartXS, 27, 13)]),
            RigPose(squash: 1, eyes: .heart, paws: .hold, fx: [RigEffect(.heartXS, 1, 6), RigEffect(.heart, 26, 9)]),
            RigPose(headDX: 1, eyes: .happy, paws: .hold,
                    fx: [RigEffect(.heart, 2, 3), RigEffect(.heartXS, 27, 5), RigEffect(.heartXS, 1, 14)]),
            RigPose(squash: 1, eyes: .heart, paws: .hold, fx: [RigEffect(.heartXS, 28, 1), RigEffect(.heart, 1, 10)]),
        ]
        out[.tired] = [
            RigPose(headDY: 1, eyes: .half, ears: .droop),
            RigPose(headDY: 1, squash: 1, eyes: .half, ears: .droop),
            RigPose(headDY: 1, eyes: .closed, mouth: .yawn, ears: .droop, paws: .hold),
            RigPose(headDY: 1, squash: 1, eyes: .half, ears: .droop, fx: [RigEffect(.sweat, 25, 6)]),
            RigPose(headDY: 2, squash: 1, eyes: .closed, ears: .droop),
        ]
        out[.dance] = [
            RigPose(dx: -1, headDX: -1, eyes: .happy, mouth: .open, tail: 2, paws: .left, fx: [RigEffect(.note, 26, 4)]),
            RigPose(dx: 1, headDX: 1, eyes: .happy, mouth: .open, paws: .right, fx: [RigEffect(.note, 2, 4)]),
        ]
        out[.wave] = [
            RigPose(eyes: .happy, mouth: .smile, ears: .perk, paws: .wave1),
            RigPose(eyes: .happy, mouth: .smile, tail: 1, paws: .wave2),
        ]
        out[.stretch] = [
            a,
            RigPose(squash: -1, eyes: .closed, ears: .perk, paws: .cheer1),
            RigPose(dy: -1, squash: -1, eyes: .closed, mouth: .yawn, ears: .perk, paws: .cheer2),
            RigPose(squash: 1, eyes: .happy, mouth: .smile, tail: 1),
            a,
        ]
        return out
    }

    /// Four poses per second: 8-frame loops (2 s) for the lively animations,
    /// 20-frame loops (5 s) for the calm ones (idle, blink, sleep, tired, stretch).
    public static func fastPoses(_ r: PetRecipe) -> [PetAnimationKind: [RigPose]] {
        let held = heldFood(r)
        var out: [PetAnimationKind: [RigPose]] = [:]
        let run = [
            RigPose(dy: -1, ears: .perk, tail: 2, paws: .run1, fx: [RigEffect(.dust, 1, 28)]),
            RigPose(squash: 1, tail: 1, paws: .run1, fx: [RigEffect(.dust, 0, 27)]),
            RigPose(dy: -1, ears: .perk, paws: .run2, fx: [RigEffect(.dust, 27, 28)]),
            RigPose(squash: 1, tail: 1, paws: .run2, fx: [RigEffect(.dust, 28, 27), RigEffect(.sweat, 26, 6)]),
        ]
        out[.run] = run + run
        let sp = [RigEffect(.spark, 1, 12), RigEffect(.sparkL, 26, 9), RigEffect(.sparkL, 0, 8), RigEffect(.spark, 27, 14)]
        out[.happy] = [
            RigPose(squash: 1, eyes: .happy, mouth: .smile, fx: [sp[0]]),
            RigPose(dy: -1, squash: -1, eyes: .happy, mouth: .open, tail: 1, paws: .up, fx: [sp[0], sp[1]]),
            RigPose(dy: -2, eyes: .happy, mouth: .open, tail: 2, paws: .up, fx: [sp[1]]),
            RigPose(dy: -1, eyes: .happy, mouth: .open, tail: 1, paws: .cheer1, fx: [sp[2]]),
            RigPose(squash: 1, eyes: .happy, mouth: .smile, fx: [sp[2], sp[3]]),
            RigPose(dy: -1, squash: -1, eyes: .happy, mouth: .open, tail: 1, paws: .up, fx: [sp[3]]),
            RigPose(dy: -2, eyes: .happy, mouth: .open, tail: 2, paws: .up, fx: [sp[0]]),
            RigPose(dy: -1, eyes: .happy, mouth: .open, tail: 1, paws: .cheer1, fx: [sp[1]]),
        ]
        let dance = [
            RigPose(dx: -1, headDX: -1, eyes: .happy, mouth: .open, tail: 2, paws: .left, fx: [RigEffect(.note, 26, 5)]),
            RigPose(squash: 1, eyes: .happy, mouth: .smile, tail: 1, paws: .up, fx: [RigEffect(.note, 26, 3)]),
            RigPose(dx: 1, headDX: 1, eyes: .happy, mouth: .open, paws: .right, fx: [RigEffect(.note, 2, 5)]),
            RigPose(squash: 1, eyes: .wink, mouth: .smile, tail: 1, paws: .up, fx: [RigEffect(.note, 2, 3)]),
        ]
        out[.dance] = dance + dance
        out[.wave] = [
            RigPose(eyes: .happy, mouth: .smile, ears: .perk, paws: .wave1),
            RigPose(eyes: .happy, mouth: .smile, tail: 1, paws: .wave2),
            RigPose(eyes: .happy, mouth: .open, ears: .perk, tail: 2, paws: .wave1),
            RigPose(eyes: .happy, mouth: .smile, tail: 1, paws: .wave2),
            RigPose(mouth: .smile, paws: .wave1),
            RigPose(mouth: .smile, tail: 1, paws: .wave2),
            RigPose(eyes: .wink, mouth: .smile, tail: 2, paws: .wave1),
            RigPose(mouth: .smile, tail: 1, paws: .wave2),
        ]
        let crumbs = RigEffect(.dust, 21, 24)
        out[.eat] = [
            RigPose(mouth: .open, ears: .perk, paws: .hold, fx: [held]),
            RigPose(squash: 1, mouth: .chomp, ears: .perk, paws: .hold, fx: [held]),
            RigPose(mouth: .open, ears: .perk, paws: .hold, fx: [held]),
            RigPose(squash: 1, eyes: .happy, mouth: .chomp, ears: .perk, paws: .hold, fx: [held, crumbs]),
            RigPose(mouth: .open, ears: .perk, paws: .hold, fx: [held]),
            RigPose(squash: 1, mouth: .chomp, ears: .perk, paws: .hold, fx: [held]),
            RigPose(eyes: .happy, mouth: .chomp, tail: 1, fx: [crumbs]),
            RigPose(eyes: .happy, mouth: .smile, tail: 2, fx: [RigEffect(.spark, 26, 12)]),
        ]
        let hearts: [[RigEffect]] = [
            [RigEffect(.heart, 2, 14)],
            [RigEffect(.heart, 2, 12)],
            [RigEffect(.heart, 2, 10), RigEffect(.heartXS, 27, 14)],
            [RigEffect(.heart, 2, 8), RigEffect(.heartXS, 27, 12)],
            [RigEffect(.heart, 2, 6), RigEffect(.heartXS, 27, 10)],
            [RigEffect(.heart, 2, 4), RigEffect(.heartXS, 27, 8)],
            [RigEffect(.heart, 2, 2), RigEffect(.heartXS, 27, 6)],
            [RigEffect(.heartXS, 27, 4), RigEffect(.heartXS, 1, 15)],
        ]
        out[.love] = (0..<8).map { i in
            RigPose(headDX: i % 4 == 1 ? -1 : (i % 4 == 3 ? 1 : 0), squash: i % 2,
                    eyes: i % 4 < 2 ? .happy : .heart, paws: .hold, fx: hearts[i])
        }
        out.merge(calmFastPoses()) { _, calm in calm }
        return out
    }

    /// Two z's rising every half second on a 2.5 s loop (frame `i` at 4 fps).
    static func zDriftFast(_ i: Int) -> [RigEffect] {
        let path = [RigEffect(.zS, 23, 12), RigEffect(.zS, 24, 10), RigEffect(.zS, 25, 7), RigEffect(.zS, 25, 5),
                    RigEffect(.zL, 26, 2), RigEffect(.zL, 26, 1), RigEffect(.zL, 27, 0)]
        let s = (i / 2) % 10
        return [s, (s + 5) % 10].compactMap { $0 < path.count ? path[$0] : nil }
    }

    /// The calm animations at four poses per second, 20 frames (5 s): slow
    /// breath (2.5 s), tail sway, quarter-second blinks.
    static func calmFastPoses() -> [PetAnimationKind: [RigPose]] {
        let breath = Array(repeating: [0, 0, 0, 0, 0, 1, 1, 1, 1, 1], count: 2).flatMap { $0 }
        let sway = Array(repeating: [0, 0, 1, 1, 2, 2, 2, 1, 1, 0], count: 2).flatMap { $0 }
        let base = (0..<20).map { RigPose(squash: breath[$0], tail: sway[$0]) }
        var out: [PetAnimationKind: [RigPose]] = [:]
        var idle = base
        idle[7] = RigPose(squash: 1, eyes: .closed, tail: 1)
        idle[15] = RigPose(squash: 1, ears: .twitch, tail: 2)
        idle[16] = idle[15]
        out[.idle] = idle
        var blink = base
        for i in [4, 12, 14] {
            blink[i] = RigPose(squash: breath[i], eyes: .closed, tail: sway[i])
        }
        out[.blink] = blink
        out[.sleep] = (0..<20).map { i in
            RigPose(headDY: 1, squash: breath[i], eyes: .closed, ears: .droop, tail: 1, fx: zDriftFast(i))
        }
        func half(squash: Int = 0, fx: [RigEffect] = []) -> RigPose {
            RigPose(headDY: 1, squash: squash, eyes: .half, ears: .droop, fx: fx)
        }
        let nod = RigPose(headDY: 2, squash: 1, eyes: .closed, ears: .droop)
        let yawn = RigPose(headDY: 1, eyes: .closed, mouth: .yawn, ears: .droop, paws: .hold)
        let sweat = { (y: Int) in [RigEffect(.sweat, 25, y)] }
        out[.tired] = [
            half(), half(), half(squash: 1), half(squash: 1),
            half(), RigPose(headDY: 1, eyes: .closed, ears: .droop), nod, nod,
            nod, half(), half(), yawn,
            yawn, yawn, half(squash: 1, fx: sweat(6)), half(squash: 1, fx: sweat(6)),
            half(squash: 1, fx: sweat(7)), half(fx: sweat(8)), half(),
            half(),
        ]
        let a = RigPose()
        let reach = RigPose(squash: -1, eyes: .closed, ears: .perk, paws: .cheer1)
        let top = RigPose(dy: -1, squash: -1, eyes: .closed, mouth: .yawn, ears: .perk, paws: .cheer2)
        out[.stretch] = [
            a, a, a, RigPose(squash: 1), reach, reach, top, top,
            top, top, reach, RigPose(squash: 1, eyes: .happy, mouth: .smile, tail: 1),
            RigPose(eyes: .happy, mouth: .smile, tail: 2), RigPose(squash: 1, eyes: .happy, mouth: .smile, tail: 1),
            RigPose(eyes: .happy, mouth: .smile), a, a, RigPose(eyes: .closed), a, a,
        ]
        return out
    }

    /// Region of the frames with the face (minimal presentation): 24x22 around the head.
    static func faceRect(_ r: PetRecipe) -> PixelRect {
        var pose = RigPose()
        pose.dy += lift(r)
        let top = RigShapes.floorDiv(Geometry(r, pose).hy, RigShapes.su) - 12
        return PixelRect(x: 4, y: max(0, min(10, top)), width: 24, height: 22)
    }

    /// The calm animations of `calmFastPoses`.
    public static let calmKinds = Set(calmFastPoses().keys)

    /// Half the poses of a fast clip, for 2 fps: the first ones (each lively
    /// loop makes its whole move in its first 4), but the wave from the open
    /// mouth to the wink (its first 4 held one pose for a second on pets with
    /// no paws, ears or tail, like Mochi).
    static func slowPoses(_ kind: PetAnimationKind, _ list: [RigPose]) -> [RigPose] {
        if kind == .wave, list.count == 8 { return [2, 3, 6, 7].map { list[$0] } }
        return Array(list.prefix(list.count * TimerMaskSchedule.islandFastRate / TimerMaskSchedule.fastRate))
    }

    /// Whether the calm animations run at 4 fps in `style`: never by default.
    /// At 4 fps they pushed the widget past its memory limit on device (the pet
    /// vanished from the island); `smooth` ("Smooth animations", off) allows
    /// them in the light styles. Clay (drawn 4x, sticker border) never.
    public static func calmFast(_ style: PetRenderStyle, smooth: Bool = false) -> Bool {
        smooth && style != .claySticker
    }

    /// The animations of a recipe (all, or `kinds`): the lively ones at 4 fps,
    /// the calm ones at 4 fps only with `calmFast`; every one at 1 fps without
    /// `fast`. `slow` (the Live Activity): those clips at 2 fps, half their
    /// poses (see `slowPoses`).
    public static func artwork(_ r: PetRecipe, fast: Bool = true, calmFast: Bool = false,
                               kinds: Set<PetAnimationKind>? = nil, slow: Bool = false) -> PetArtwork {
        var poses = poses(r)
        var fps: [PetAnimationKind: Int] = [:]
        if fast {
            for (kind, list) in fastPoses(r) where calmFast || !calmKinds.contains(kind) {
                poses[kind] = slow ? slowPoses(kind, list) : list
                fps[kind] = slow ? TimerMaskSchedule.islandFastRate : TimerMaskSchedule.fastRate
            }
        }
        let face = faceRect(r)
        var drawn: [RigPose: PixelSprite] = [:]
        var clips: [PetAnimationKind: PetAnimationClip] = [:]
        for (kind, list) in poses where kinds?.contains(kind) ?? true {
            let frames = list.map { pose in
                if let frame = drawn[pose] { return frame }
                let frame = draw(r, pose)
                drawn[pose] = frame
                return frame
            }
            clips[kind] = PetAnimationClip(kind: kind, frames: frames, face: face, fps: fps[kind] ?? 1)
        }
        return PetArtwork(palette: palette(r), frameSize: frameSize, clips: clips)
    }
}
