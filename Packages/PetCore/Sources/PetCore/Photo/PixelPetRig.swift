import Foundation

/// The 11 animations of a pixelated pet, made from its drawing at rest:
/// breathing, blinking, hopping, swaying, eyes that close or turn into
/// hearts, and little hearts, sparkles, z's, a cookie or a waving paw drawn
/// around it. Calm animations at 1 fps, lively ones at 4 fps, like rig pets.
public enum PixelPetRig {
    public static let frameSize = PixelSize(width: 32, height: 32)

    enum Eyes { case open, closed, half, happy, hearts }

    // Effect colours, after the pet's own.
    static let effects: [UInt32] = [0xFF6FA0, 0xFFE28A, 0xA9D8FF, 0xFFB570, 0xE07B5A]

    /// `slow` (the Live Activity): the lively clips at 2 fps, 4 of their frames.
    public static func artwork(_ pet: PixelPet, fast: Bool = true, slow: Bool = false) -> PetArtwork {
        guard let drawing = pet.sprite else { return PetArtwork(palette: [], frameSize: frameSize, clips: [:]) }
        let fx = Effects(first: UInt8(pet.colors.count + 1))
        let base = dressed(drawing, pet, fx: fx, face: true)
        let rig = Rig(base: base, pet: pet, fx: fx)
        var clips: [PetAnimationKind: PetAnimationClip] = [:]
        let face = rig.face
        for kind in PetAnimationKind.allCases {
            let lively = rig.lively(kind)
            if fast, let lively {
                clips[kind] = slow
                    ? PetAnimationClip(kind: kind, frames: slowFrames(kind).map { lively[$0] }, face: face,
                                       fps: TimerMaskSchedule.islandFastRate)
                    : PetAnimationClip(kind: kind, frames: lively, face: face, fps: TimerMaskSchedule.fastRate)
            } else {
                let calm = rig.calm(kind) ?? lively.map { [$0[0], $0[$0.count / 2]] } ?? [base]
                clips[kind] = PetAnimationClip(kind: kind, frames: calm, face: face)
            }
        }
        let palette = [RGBA.clear] + (pet.colors + effects).map { RGBA(hex: $0 << 8 | 0xFF) }
        var art = PetArtwork(palette: palette, frameSize: frameSize, clips: clips)
        art.roles = StyleRoles(outline: Int(PixelPet.outline), fur: Int(PixelPet.fur), eye: Int(pet.eye),
                               shine: Int(pet.shine))
        return art
    }

    /// The 4 of 8 lively frames kept at 2 fps: in a row for a step, a wave, a
    /// bite; spread out where the move spans all 8 (a hop up and down, hearts
    /// rising, a dance to both sides).
    static func slowFrames(_ kind: PetAnimationKind) -> [Int] {
        switch kind {
        case .happy: [0, 2, 3, 5]
        case .love, .dance: [0, 2, 4, 6]
        default: [0, 1, 2, 3]
        }
    }

    /// Draws the eyes in a state (open: with their shine).
    static func drawEyes(_ sprite: inout PixelSprite, _ pet: PixelPet, _ eyes: Eyes, fx: Effects? = nil) {
        let w = pet.eyeWidth, h = pet.eyeHeight
        for eye in pet.eyes {
            // The fur under the eye: the colour of the pixel just above it.
            let lid = sprite[eye.x, eye.y - 1] > 1 && sprite[eye.x, eye.y - 1] < pet.eye
                ? sprite[eye.x, eye.y - 1] : PixelPet.fur
            for dy in 0..<h {
                for dx in 0..<w { sprite[eye.x + dx, eye.y + dy] = lid }
            }
            let low = eye.y + h - 1
            switch eyes {
            case .open:
                for dy in 0..<h {
                    for dx in 0..<w { sprite[eye.x + dx, eye.y + dy] = pet.eye }
                }
                if w > 1 {
                    sprite[eye.x, eye.y] = pet.shine
                    if pet.lightEyes { sprite[eye.x + 1, eye.y + 1] = PixelPet.outline }
                }
            case .closed:
                for dx in 0..<w { sprite[eye.x + dx, low] = pet.eye }
            case .half:
                for dx in 0..<w { sprite[eye.x + dx, low] = pet.eye }
                for dx in 0..<w { sprite[eye.x + dx, low - 1] = pet.eye }
            case .happy:
                // ^ ^
                if w > 1 {
                    sprite[eye.x, low] = pet.eye
                    sprite[eye.x + 1, low - 1] = pet.eye
                    sprite[eye.x + 2, low] = sprite[eye.x + 2, low] > 1 && sprite[eye.x + 2, low] < pet.eye
                        ? pet.eye : sprite[eye.x + 2, low]
                } else {
                    sprite[eye.x, low - 1] = pet.eye
                }
            case .hearts:
                let heart = fx?.heart ?? pet.blush
                for dx in 0..<w { sprite[eye.x + dx, low - 1] = heart }
                sprite[eye.x + (w - 1) / 2, low] = heart
                if w > 1 { sprite[eye.x + 1, low] = heart }
            }
        }
    }

    /// The pet's accessories drawn on `sprite` (`face`: the drawing at rest,
    /// where the eyes are known, so glasses and scarf too).
    static func dressed(_ sprite: PixelSprite, _ pet: PixelPet, fx: Effects, face: Bool) -> PixelSprite {
        guard let worn = pet.accessories, !worn.isEmpty, let box = sprite.opaqueBounds else { return sprite }
        var s = sprite
        let w = pet.eyeWidth, h = pet.eyeHeight
        let cx = face && !pet.eyes.isEmpty
            ? (pet.eyes.map(\.x).reduce(0, +) / pet.eyes.count) + w / 2 : box.x + box.width / 2
        var top = box.y
        for y in box.y..<(box.y + box.height) where s[cx, y] != 0 {
            top = y
            break
        }
        let colours: [Character: UInt8] = ["p": fx.heart, "y": fx.spark, "b": fx.zzz, "o": fx.food,
                                           "s": fx.foodShade, "k": PixelPet.outline]
        func stamp(_ rows: [String], _ x0: Int, _ y0: Int) {
            for (dy, row) in rows.enumerated() {
                for (dx, ch) in row.enumerated() {
                    if let c = colours[ch] { s[x0 + dx, y0 + dy] = c }
                }
            }
        }
        for accessory in worn {
            switch accessory {
            case .bow:
                stamp(["pp.pp", "ppspp", "pp.pp"], min(cx + 3, 27), max(0, top - 1))
            case .cap:
                stamp(["...bbbbb...", "..bbbbbbb..", "sssssssssss"], cx - 5, max(0, top - 2))
            case .crown:
                stamp(["y.y.y", "yyyyy", "yoyoy"], cx - 2, max(0, top - 2))
            case .heartGlasses where face:
                for eye in pet.eyes {
                    for x in (eye.x - 1)...(eye.x + w) {
                        s[x, eye.y - 1] = fx.heart
                        s[x, eye.y + h] = fx.heart
                    }
                    for y in eye.y..<(eye.y + h) {
                        s[eye.x - 1, y] = fx.heart
                        s[eye.x + w, y] = fx.heart
                    }
                }
                let sorted = pet.eyes.sorted { $0.x < $1.x }
                if sorted.count == 2 {
                    for x in (sorted[0].x + w + 1)..<max(sorted[0].x + w + 1, sorted[1].x - 1) {
                        s[x, sorted[0].y] = fx.heart
                    }
                }
            case .scarf where face:
                let y0 = (pet.eyes.map(\.y).max() ?? box.y + 6) + h + 4
                var right = 0
                for x in 0..<s.width where s[x, y0] != 0 {
                    right = x
                    if s[x, y0] != PixelPet.outline { s[x, y0] = fx.food }
                    if s[x, y0 + 1] != 0, s[x, y0 + 1] != PixelPet.outline { s[x, y0 + 1] = fx.foodShade }
                }
                if right > 2 {
                    s[right - 2, y0 + 2] = fx.food
                    s[right - 2, y0 + 3] = fx.food
                    s[right - 3, y0 + 2] = fx.foodShade
                }
            default:
                break
            }
        }
        return s
    }

    struct Effects {
        let heart: UInt8, spark: UInt8, zzz: UInt8, food: UInt8, foodShade: UInt8

        init(first: UInt8) {
            heart = first
            spark = first + 1
            zzz = first + 2
            food = first + 3
            foodShade = first + 4
        }
    }

    struct Rig {
        let base: PixelSprite
        let pet: PixelPet
        let fx: Effects
        let box: PixelRect
        /// Told where each effect lands (tests).
        var effectTrace: ((PixelRect) -> Void)?

        init(base: PixelSprite, pet: PixelPet, fx: Effects) {
            self.base = base
            self.pet = pet
            self.fx = fx
            box = base.opaqueBounds ?? PixelRect(x: 4, y: 6, width: 24, height: 24)
        }

        /// Around the eyes, for the minimal island (24 × 22 like rig pets).
        var face: PixelRect {
            let eyes = pet.eyes.isEmpty ? [PixelPoint(x: box.x + box.width / 2, y: box.y + 4)] : pet.eyes
            let cx = eyes.map(\.x).reduce(0, +) / eyes.count + pet.eyeWidth / 2
            let cy = eyes.map(\.y).reduce(0, +) / eyes.count
            return PixelRect(x: max(0, min(8, cx - 12)), y: max(0, min(10, cy - 9)), width: 24, height: 22)
        }

        /// The middle of the body: rows above it move when breathing or stretching.
        var waist: Int { box.y + box.height * 3 / 5 }

        func with(_ eyes: Eyes, _ sprite: PixelSprite? = nil) -> PixelSprite {
            var s = sprite ?? base
            PixelPetRig.drawEyes(&s, pet, eyes, fx: fx)
            return s
        }

        // MARK: Moves

        func shifted(_ s: PixelSprite, dx: Int = 0, dy: Int = 0) -> PixelSprite {
            var out = PixelSprite(width: s.width, height: s.height)
            for y in 0..<s.height {
                for x in 0..<s.width { out[x + dx, y + dy] = s[x, y] }
            }
            return out
        }

        /// Rows above the waist move down `n` (a breath out) or up (`n` < 0, a stretch).
        func squashed(_ s: PixelSprite, _ n: Int) -> PixelSprite {
            var out = s
            if n > 0 {
                for y in stride(from: waist, through: 0, by: -1) {
                    for x in 0..<s.width { out[x, y] = y - n >= 0 ? s[x, y - n] : 0 }
                }
            } else if n < 0 {
                let up = -n
                for y in 0..<waist {
                    for x in 0..<s.width { out[x, y] = s[x, y + up] }
                }
                for y in max(0, waist - up)..<waist {
                    for x in 0..<s.width { out[x, y] = s[x, waist] }
                }
            }
            return out
        }

        /// The upper body leans `dir` pixels sideways.
        func swayed(_ s: PixelSprite, _ dir: Int) -> PixelSprite {
            var out = s
            for y in 0..<waist {
                for x in 0..<s.width { out[x, y] = s[x - dir, y] }
            }
            return out
        }

        /// Draws `rows` on the transparent pixels from (x, y). Effects (`fit`:
        /// sparks, hearts, z's, food) move inside the frame rather than leave it.
        func stamp(_ s: inout PixelSprite, _ rows: [String], _ x: Int, _ y: Int, _ color: UInt8, shade: UInt8? = nil,
                   fit: Bool = true) {
            var x = x, y = y
            if fit {
                let width = rows.map(\.count).max() ?? 0
                x = max(0, min(x, s.width - width))
                y = max(0, min(y, s.height - rows.count))
                effectTrace?(PixelRect(x: x, y: y, width: width, height: rows.count))
            }
            for (dy, row) in rows.enumerated() {
                for (dx, ch) in row.enumerated() where ch != "." {
                    let px = x + dx, py = y + dy
                    guard px >= 0, py >= 0, px < s.width, py < s.height, s[px, py] == 0 else { continue }
                    s[px, py] = ch == "s" ? (shade ?? color) : color
                }
            }
        }

        var top: Int { box.y }
        var right: Int { box.x + box.width }

        func heart(_ s: inout PixelSprite, _ x: Int, _ y: Int) { stamp(&s, ["x.x", "xxx", ".x."], x, y, fx.heart) }
        func spark(_ s: inout PixelSprite, _ x: Int, _ y: Int) { stamp(&s, [".x.", "xxx", ".x."], x, y, fx.spark) }
        func zed(_ s: inout PixelSprite, _ x: Int, _ y: Int, big: Bool) {
            stamp(&s, big ? ["xxx", ".x.", "xxx"] : ["xx", "xx"], x, y, fx.zzz)
        }

        // MARK: Clips

        /// 1 fps clips (2, 5 or 10 frames).
        func calm(_ kind: PetAnimationKind) -> [PixelSprite]? {
            switch kind {
            case .idle:
                return [base, squashed(base, 1)]
            case .blink:
                return [base, base, base, base, with(.closed)]
            case .sleep:
                // A real photo lying down, when added.
                if let lying = pet.pose("sleep").map({ PixelPetRig.dressed($0, pet, fx: fx, face: false) }) {
                    let box = lying.opaqueBounds ?? self.box
                    var a = lying, b = squashed(lying, 1)
                    zed(&a, box.x + box.width - 1, box.y - 3, big: false)
                    zed(&b, box.x + box.width, box.y - 5, big: true)
                    return [a, b]
                }
                var a = with(.closed), b = with(.closed, squashed(base, 1))
                zed(&a, right - 1, top - 3, big: false)
                zed(&b, right, top - 5, big: true)
                return [a, b]
            case .tired:
                var a = with(.half)
                stamp(&a, ["x", "x"], right, top + 1, fx.zzz)
                return [a, with(.half, squashed(base, 1))]
            case .stretch:
                return [with(.happy, squashed(base, -2)), with(.closed, squashed(base, 1))]
            default:
                return nil
            }
        }

        /// 4 fps clips (8 frames, a 2 second cycle).
        func lively(_ kind: PetAnimationKind) -> [PixelSprite]? {
            switch kind {
            case .run:
                // A real photo from the side, when added: it trots with a bob.
                if let side = pet.pose("run").map({ PixelPetRig.dressed($0, pet, fx: fx, face: false) }) {
                    let box = side.opaqueBounds ?? self.box
                    return (0..<8).map { i in
                        var s = shifted(side, dx: i % 4 < 2 ? 0 : 1, dy: i % 2 == 0 ? 0 : -1)
                        if i % 2 == 1 { stamp(&s, ["xx"], box.x - 3, box.y + box.height * 3 / 5, fx.zzz) }
                        return s
                    }
                }
                // From the drawing at rest: leaning into the run, hopping.
                return (0..<8).map { i in
                    var s = shifted(swayed(with(.open), i % 2 == 0 ? 1 : 0), dx: i % 4 < 2 ? 0 : 1,
                                    dy: i % 2 == 0 ? 0 : -1)
                    if i % 2 == 1 { stamp(&s, ["xx"], box.x - 3, waist, fx.zzz) }
                    return s
                }
            case .happy:
                let hop = [0, -1, -2, -3, -2, -1, 0, 0]
                return hop.enumerated().map { i, dy in
                    var s = shifted(with(.happy), dy: dy)
                    if (2...4).contains(i) {
                        spark(&s, box.x - 3, top - 1 + dy)
                        spark(&s, right, top + dy)
                    }
                    return s
                }
            case .love:
                return (0..<8).map { i in
                    var s = with(i >= 2 && i <= 5 ? .hearts : .happy)
                    heart(&s, right - 2, top - 2 - i / 2)
                    if i >= 4 { heart(&s, box.x, top - 1 - (i - 4) / 2) }
                    return s
                }
            case .dance:
                let sway = [0, 1, 1, 0, 0, -1, -1, 0]
                return sway.enumerated().map { i, dir in
                    var s = shifted(swayed(with(.happy), dir), dy: i % 4 == 0 ? -1 : 0)
                    stamp(&s, [".x", ".x", "xx"], i < 4 ? right : box.x - 3, top - 1 + (i % 4) / 2, fx.zzz)
                    return s
                }
            case .wave:
                let paw = [0, -2, -3, -2, 0, -2, -3, -2]
                return paw.map { dy in
                    var s = with(.happy)
                    let y = waist - 2 + dy
                    stamp(&s, [".o.", "ofo", "ofo"], right - 1, y, PixelPet.outline, fit: false)
                    for (px, py) in [(right, y + 1), (right, y + 2)] where s[px, py] == PixelPet.outline {
                        s[px, py] = PixelPet.fur
                    }
                    return s
                }
            case .eat:
                return (0..<8).map { i in
                    var s = with(i % 2 == 0 ? .happy : .closed, i % 2 == 0 ? base : squashed(base, 1))
                    let x = right - 1, y = waist - 1
                    let cookie = i < 4 ? ["xx", "sx"] : i < 6 ? ["x.", "sx"] : ["..", "s."]
                    stamp(&s, cookie, x, y, fx.food, shade: fx.foodShade)
                    return s
                }
            default:
                return nil
            }
        }
    }
}
