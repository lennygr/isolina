import Foundation

/// One pose of a rig pet: where the parts are and what the face does.
public struct RigPose: Hashable, Sendable {
    public enum Eyes: String, Hashable, Sendable { case open, closed, happy, sleepy, half, wink, heart }
    public enum Mouth: String, Hashable, Sendable { case open, chomp, yawn, smile }
    public enum Ears: String, Hashable, Sendable { case normal, perk, droop, twitch }
    public enum Paws: String, Hashable, Sendable {
        case down, up, left, right, wave1, wave2, run1, run2, hold, cheer1, cheer2
    }

    /// Whole pet, pixels (negative = up).
    public var dy = 0
    public var dx = 0
    /// Head relative to the body, pixels.
    public var headDX = 0
    public var headDY = 0
    /// Body: +1 wider and lower, -1 taller.
    public var squash = 0
    public var eyes: Eyes = .open
    /// Nil: the recipe's mouth.
    public var mouth: Mouth?
    public var ears: Ears = .normal
    /// Tail sway phase, 0...2.
    public var tail = 0
    public var paws: Paws = .down
    public var fx: [RigEffect] = []

    public init(dy: Int = 0, dx: Int = 0, headDX: Int = 0, headDY: Int = 0, squash: Int = 0,
                eyes: Eyes = .open, mouth: Mouth? = nil, ears: Ears = .normal, tail: Int = 0,
                paws: Paws = .down, fx: [RigEffect] = []) {
        self.dy = dy
        self.dx = dx
        self.headDX = headDX
        self.headDY = headDY
        self.squash = squash
        self.eyes = eyes
        self.mouth = mouth
        self.ears = ears
        self.tail = tail
        self.paws = paws
        self.fx = fx
    }
}

/// A small glyph drawn over the pet (hearts, sparkles, food...), top-left at x, y.
public struct RigEffect: Hashable, Sendable {
    public enum Glyph: String, Hashable, Sendable {
        case heart, heartXS, spark, sparkL, zS, zL, note, dust, sweat
        case fish, carrot, seed, cookie, berry
    }

    public var glyph: Glyph
    public var x: Int
    public var y: Int

    public init(_ glyph: Glyph, _ x: Int, _ y: Int) {
        self.glyph = glyph
        self.x = x
        self.y = y
    }
}

/// Draws rig pets: a port of `draw()` in `Tools/art/rig.py`, pixel for pixel
/// (see `RigGoldenTests`). 32x32 frames, sitting pose, facing the viewer.
public enum PetRig {
    public static let frameSize = PixelSize(width: 32, height: 32)

    public static func palette(_ recipe: PetRecipe) -> [RGBA] {
        RigPalette.palette(recipe.colors)
    }

    public static func draw(_ r: PetRecipe, _ pose: RigPose) -> PixelSprite {
        var p = pose
        p.dy += lift(r)
        var g = RigCanvas()
        let f = Geometry(r, p)
        drawWings(&g, r, p, f)
        drawTail(&g, r, p, f)
        drawBody(&g, r, p, f)
        let hanging = r.ears == .puppy || r.ears == .lop
        if !hanging { drawEars(&g, r, p, f) }
        drawHead(&g, r, p, f)
        if r.cheeks == .jowls { drawJowls(&g, f) }
        if hanging { drawEars(&g, r, p, f) }
        drawFace(&g, r, p, f)
        drawArms(&g, r, p, f)
        drawAccessories(&g, r, p, f)
        for e in p.fx {
            if let food = foodGlyphs[e.glyph] {
                g.stampOutlined(food, e.x, e.y)
            } else if let rows = fxGlyphs[e.glyph] {
                g.stamp(rows, e.x, e.y)
            }
        }
        return g.sprite
    }

    /// Pixels the whole pet moves down to make room for tall ears.
    static func lift(_ r: PetRecipe) -> Int {
        r.ears == .bunny || r.ears == .unicorn ? 1 : 0
    }

    // MARK: - Geometry (sub-units)

    struct Geometry {
        var hx: Int, hy: Int, hrx: Int, hry: Int
        var bx: Int, by: Int, brx: Int, bry: Int

        init(_ r: PetRecipe, _ p: RigPose) {
            let su = RigShapes.su
            let ox = p.dx * su, oy = p.dy * su
            hx = 128 + ox + p.headDX * su
            hy = 108 + oy + p.headDY * su
            hrx = 85
            hry = 63
            bx = 128 + ox
            by = 205 + oy
            brx = 50
            bry = 37
            switch r.body {
            case .chubby:
                (hrx, hry, brx, bry, by) = (87, 64, 62, 40, 204 + oy)
            case .slim:
                (hrx, hry, brx, bry) = (82, 62, 44, 38)
            case .egg:
                (hry, hy, brx, bry, by) = (66, 112 + oy + p.headDY * su, 72, 52, 192 + oy)
            case .ghost:
                (hrx, hry, by, brx, bry) = (84, 70, 196 + oy, 70, 44)
            case .blob:
                (hrx, hry, hy, brx, bry, by) = (96, 72, 150 + oy + p.headDY * su, 96, 40, 196 + oy)
            case .long:
                (hrx, hry, brx, bry, by) = (83, 62, 98, 30, 212 + oy)
            case .round:
                break
            }
            if p.squash > 0 {
                brx += 4
                bry -= 4
                by += 4
            } else if p.squash < 0 {
                brx -= 3
                bry += 5
                by -= 5
                hy -= 6
            }
        }
    }

    // MARK: - Glyphs

    static let eyeShapes: [PetEyes: [String]] = [
        .sparkle: ["lee", "eee", "eee"],
        .dot: ["ee", "ee"],
        .big: ["lee", "eee", "eee", "eee"],
        .oval: ["le", "ee", "ee"],
    ]
    static let eyeStates: [RigPose.Eyes: [String]] = [
        .closed: ["...", "...", "eee"],
        .happy: ["...", ".e.", "e.e"],
        .sleepy: ["...", "eee", ".e."],
        .half: ["...", "eee", "eee"],
        .heart: ["h.h", "hhh", ".h."],
    ]
    static let fxGlyphs: [RigEffect.Glyph: [String]] = [
        .heart: ["hh.hh", "hhhhh", ".hhh.", "..h.."],
        .heartXS: ["h.h", "hhh", ".h."],
        .spark: [".y.", "yyy", ".y."],
        .sparkL: ["..y..", "..y..", "yyyyy", "..y..", "..y.."],
        .zS: ["zzzz", "...z", "..z.", ".z..", "zzzz"],
        .zL: ["zzzzz", "...z.", "..z..", ".z...", "zzzzz"],
        .note: ["..zz", "..zz", "..z.", "zzz.", "zz.."],
        .dust: [".ll.", "llll"],
        .sweat: [".z", "zz"],
    ]
    /// Food held while eating: drawn with an outline of its own.
    static let foodGlyphs: [RigEffect.Glyph: [String]] = [
        .fish: [".ii..i", "iiiiii", "ilii.i", ".ii..."],
        .carrot: ["...ff", "..kf.", ".kk..", "kK...", "k...."],
        .seed: [".k.", "kKk", "kkk", ".k."],
        .cookie: [".kk.", "kKkk", "kkKk", ".kk."],
        .berry: [".ff.", "kkkk", "kKkk", ".kk."],
    ]

    // MARK: - Parts

    static func drawWings(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        guard r.wings != .none else { return }
        let flap = [RigPose.Paws.up, .run1, .wave1].contains(p.paws) ? -8 : 0
        for side in [-1, 1] {
            if r.wings == .dragon {
                let pts = [(f.bx + side * 30, f.by - 30), (f.bx + side * 78, f.by - 66 + flap),
                           (f.bx + side * 86, f.by - 30 + flap), (f.bx + side * 70, f.by - 22),
                           (f.bx + side * 62, f.by - 8)]
                g.part(RigShapes.polygon(pts), RigPalette.feat)
                let ribs = RigShapes.capsule([(f.bx + side * 40, f.by - 28), (f.bx + side * 76, f.by - 56 + flap)], 1)
                g.paint(ribs, RigPalette.featShade, onlyOver: [RigPalette.feat])
            } else {
                let m = RigShapes.ellipse(f.bx + side * 64, f.by - 34 + flap, 30, 20)
                    .union(RigShapes.ellipse(f.bx + side * 50, f.by - 18, 22, 14))
                g.part(m, RigPalette.shine)
                g.shadeBottom(m, fill: RigPalette.shine, shade: RigPalette.zzz)
            }
        }
    }

    static func drawTail(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        let bx = f.bx, by = f.by
        let sway = [0, 6, 12][((p.tail % 3) + 3) % 3]
        switch r.tail {
        case .cat:
            let pts = [(bx + 36, by + 19), (bx + 68, by + 15), (bx + 84, by - 5),
                       (bx + 86 + sway / 2, by - 33), (bx + 78 + sway, by - 49)]
            let m = RigShapes.capsule(pts, 10)
            g.part(m, RigPalette.fur)
            let top = RigShapes.top(of: m)
            let tip = m.filter { $0.y <= top + 1 }
            g.paint(tip, r.pattern != .plain ? RigPalette.sec : RigPalette.acc, onlyOver: [RigPalette.fur])
        case .puff:
            g.part(RigShapes.ellipse(bx + 50, by + 14 - sway / 3, 13, 12), RigPalette.sec)
        case .fluffy:
            let pts = [(bx + 30, by + 22), (bx + 70, by + 16), (bx + 92, by - 10), (bx + 92 + sway / 2, by - 44)]
            let m = RigShapes.capsule(pts, 16)
            g.part(m, RigPalette.fur)
            for y in stride(from: by - 40, to: by + 30, by: 18) {
                let band = m.filter { y <= $0.y * RigShapes.su + 4 && $0.y * RigShapes.su + 4 < y + 8 }
                g.paint(band, RigPalette.secShade, onlyOver: [RigPalette.fur])
            }
        case .dragon:
            let m = RigShapes.capsule([(bx + 36, by + 22), (bx + 70, by + 20), (bx + 92, by + 2 - sway / 2)], 9)
            let spikes = RigShapes.polygon([(bx + 60, by + 12), (bx + 68, by - 2), (bx + 76, by + 12)])
                .union(RigShapes.polygon([(bx + 80, by + 4), (bx + 92, by - 12 - sway / 2), (bx + 94, by + 4)]))
            g.part(spikes, RigPalette.feat)
            g.part(m, RigPalette.fur)
        case .curl:
            let pts = [(bx + 40, by + 10), (bx + 62, by + 2), (bx + 66, by - 16 - sway / 2), (bx + 54, by - 22)]
            g.part(RigShapes.capsule(pts, 8), RigPalette.fur)
        case .none:
            break
        }
    }

    /// Body mask, head mask, and whether they merge into one shape.
    static func silhouette(_ r: PetRecipe, _ f: Geometry) -> (body: RigMask, head: RigMask, merged: Bool) {
        let head = RigShapes.ellipse(f.hx, f.hy, f.hrx, f.hry)
        switch r.body {
        case .ghost:
            var skirt = RigShapes.rect(f.bx - f.brx, f.hy, f.bx + f.brx, f.by + 24)
            skirt.formUnion(RigShapes.ellipse(f.bx, f.by - 6, f.brx, f.bry))
            for k in 0..<4 {
                skirt.formUnion(RigShapes.ellipse(f.bx - f.brx + 18 + k * 35, f.by + 24, 18, 12))
            }
            return (skirt, head, true)
        case .blob:
            return (RigShapes.ellipse(f.bx, f.by - 4, f.brx, f.bry + 4), head, true)
        default:
            return (RigShapes.ellipse(f.bx, f.by, f.brx, f.bry), head, false)
        }
    }

    static func drawBody(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        let s = silhouette(r, f)
        guard !s.merged else { return }   // drawn with the head
        g.part(s.body, RigPalette.fur)
        paintBodyPattern(&g, r, f)
        g.shadeBottom(s.body, fill: RigPalette.fur, shade: RigPalette.furShade)
        drawLegs(&g, r, p, f, s.body)
    }

    static func paintBodyPattern(_ g: inout RigCanvas, _ r: PetRecipe, _ f: Geometry) {
        let fur: Set<UInt8> = [RigPalette.fur]
        if r.pattern == .belly || r.pattern == .mask || r.body == .egg {
            g.paint(RigShapes.ellipse(f.bx, f.by + 6, f.brx - 16, f.bry - 8), RigPalette.sec, onlyOver: fur)
        } else if r.pattern == .spots {
            for (sx, sy) in [(-20, -10), (16, 8)] {
                g.paint(RigShapes.ellipse(f.bx + sx, f.by + sy, 10, 8), RigPalette.sec, onlyOver: fur)
            }
        } else if r.pattern == .stripes {
            for sx in [-34, 34] {
                g.paint(RigShapes.rect(f.bx + sx - 4, f.by - 20, f.bx + sx + 4, f.by + 4), RigPalette.furShade,
                        onlyOver: fur)
            }
        }
    }

    /// Two legs hinted by a short line between them; coloured feet for socks.
    static func drawLegs(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry, _ body: RigMask) {
        let bottom = RigShapes.bottom(of: body)
        let cx = RigShapes.floorDiv(f.bx, RigShapes.su)
        if r.body == .egg {
            for side in [-1, 1] {
                g.stamp(["ff", "FF"], side < 0 ? cx - 3 : cx + 1, bottom)
            }
            return
        }
        let run = p.paws == .run1 ? -1 : (p.paws == .run2 ? 1 : 0)
        for y in (bottom - 1)...bottom {
            g.set(cx - 1, y, RigPalette.out)
        }
        if r.pattern == .socks || r.pattern == .mask {
            let feet = r.pattern == .mask ? RigPalette.secShade : RigPalette.sec
            for q in body where q.y >= bottom - 1 && [RigPalette.fur, RigPalette.furShade].contains(g.get(q.x, q.y)) {
                g.set(q.x, q.y, feet)
            }
        }
        if run != 0 {
            // The lifted foot: a gap under one leg.
            let lx = run < 0 ? cx - 3 : cx + 2
            for x in lx...(lx + 1) {
                g.set(x, bottom + 1, 0)
                g.set(x, bottom, RigPalette.out)
            }
        }
    }

    static func drawEars(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        let hx = f.hx, hy = f.hy
        let droop = p.ears == .droop
        let perk = p.ears == .perk ? -6 : 0
        for side in [-1, 1] {
            let twitch = p.ears == .twitch && side < 0
            func at(_ pts: [(Int, Int)]) -> [(Int, Int)] {
                pts.map { (hx + side * $0.0, hy + $0.1) }
            }
            switch r.ears {
            case .cat, .unicorn:
                var outer = [(77, -20), (62, -87 + perk), (20, -54)]
                var inner = [(66, -41), (59, -70 + perk), (37, -52)]
                if r.ears == .unicorn {
                    outer = [(70, -30), (58, -82 + perk), (26, -56)]
                    inner = [(60, -44), (56, -68 + perk), (38, -54)]
                }
                if droop {
                    outer = [(80, -16), (78, -70), (24, -50)]
                    inner = [(70, -34), (72, -56), (40, -48)]
                }
                if twitch {
                    outer = [(80, -20), (86, -84), (22, -54)]
                    inner = [(68, -40), (76, -66), (38, -52)]
                }
                g.part(RigShapes.polygon(at(outer)), RigPalette.fur)
                g.paint(RigShapes.polygon(at(inner)), RigPalette.acc)
            case .fox:
                var outer = [(84, -10), (80, -76 + perk), (60, -90 + perk), (24, -56)]
                var inner = [(70, -34), (68, -70 + perk), (58, -76 + perk), (38, -54)]
                if droop {
                    outer = [(88, -6), (92, -60), (76, -72), (28, -50)]
                    inner = [(74, -26), (80, -56), (70, -60), (42, -48)]
                }
                g.part(RigShapes.polygon(at(outer)), RigPalette.fur)
                g.paint(RigShapes.polygon(at(inner)), RigPalette.sec)
            case .bunny:
                let top = droop ? -60 : -100 + perk
                let tipX = droop ? 86 : 40
                g.part(RigShapes.capsule(at([(26, -40), (tipX, top)]), 12), RigPalette.fur)
                g.paint(RigShapes.capsule(at([(28, -46), (tipX, top + 4)]), 4), RigPalette.acc)
            case .bear, .mouse:
                let rad = r.ears == .bear ? 18 : 15
                let cx = r.ears == .bear ? 60 : 62
                let cy = (r.ears == .bear ? -50 : -46) + (droop ? 6 : 0)
                g.part(RigShapes.ellipse(hx + side * cx, hy + cy + perk, rad, rad), RigPalette.fur)
                g.paint(RigShapes.ellipse(hx + side * cx, hy + cy + perk, rad - 8, rad - 8), RigPalette.acc)
            case .puppy:
                let flap = p.ears == .perk ? -6 : (droop ? 6 : 0)
                let pts = [(62, -54), (88, -44 + flap), (100, -6 + flap), (94, 20 + flap), (78, 22 + flap), (66, -14)]
                g.part(RigShapes.polygon(at(pts)), RigPalette.sec)
            case .lop:
                let flap = p.ears == .perk ? -6 : (droop ? 6 : 0)
                let pts = [(58, -52), (88, -40 + flap), (102, 14 + flap), (98, 72 + flap), (76, 80 + flap), (64, -4)]
                g.part(RigShapes.polygon(at(pts)), RigPalette.sec)
            case .dragon:
                g.part(RigShapes.polygon(at([(40, -50), (58, -92 + perk), (62, -48)])), RigPalette.feat)
            case .frog:
                g.part(RigShapes.ellipse(hx + side * 44, hy - 50, 24, 22), RigPalette.fur)
            case .none:
                break
            }
        }
    }

    /// Droopy cheeks on the lower sides of the face.
    static func drawJowls(_ g: inout RigCanvas, _ f: Geometry) {
        for side in [-1, 1] {
            g.part(RigShapes.ellipse(f.hx + side * 44, f.hy + 40, 24, 16), RigPalette.fur)
        }
    }

    static func drawHead(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        let s = silhouette(r, f)
        let fur: Set<UInt8> = [RigPalette.fur]
        if s.merged {
            let all = s.body.union(s.head)
            g.part(all, RigPalette.fur)
            g.shadeBottom(all, fill: RigPalette.fur, shade: RigPalette.furShade)
            if r.body == .blob {
                g.paint(RigShapes.ellipse(f.hx - 40, f.hy - 34, 10, 6), RigPalette.shine, onlyOver: fur)
            }
        } else {
            g.part(s.head, RigPalette.fur)
        }
        let hx = f.hx, hy = f.hy
        switch r.pattern {
        case .mask:
            g.paint(RigShapes.ellipse(hx, hy + 30, 44, 26), RigPalette.sec, onlyOver: fur)
            for side in [-1, 1] {
                g.paint(RigShapes.ellipse(hx + side * 30, hy - 14, 8, 6), RigPalette.sec, onlyOver: fur)
            }
        case .belly where r.body != .egg:
            g.paint(RigShapes.ellipse(hx, hy + 18, 30, 17), RigPalette.sec, onlyOver: fur)
        case .stripes:
            for sx in [-12, 0, 12] {
                g.paint(RigShapes.rect(hx + sx - 4, hy - 62, hx + sx + 4, hy - 38), RigPalette.furShade, onlyOver: fur)
            }
        case .spots:
            g.paint(RigShapes.ellipse(hx + 44, hy - 28, 18, 14), RigPalette.sec, onlyOver: fur)
        case .patch:
            g.paint(RigShapes.ellipse(hx + 44, hy - 38, 26, 20), RigPalette.sec, onlyOver: fur)
        case .mane:
            let mane = RigShapes.ellipse(hx - 4, hy - 52, 46, 15)
                .union(RigShapes.ellipse(hx + 74, hy - 30, 12, 26))
                .union(RigShapes.ellipse(hx - 34, hy - 42, 18, 12))
            g.part(mane, RigPalette.sec)
            g.paint(RigShapes.ellipse(hx + 14, hy - 58, 18, 5), RigPalette.secShade, onlyOver: [RigPalette.sec])
        default:
            break
        }
        if r.ears == .unicorn {
            let horn = RigShapes.polygon([(hx - 14, hy - 50), (hx + 2, hy - 110), (hx + 14, hy - 50)])
            g.part(horn, RigPalette.feat)
            for y in stride(from: hy - 96, to: hy - 56, by: 14) {
                let band = horn.filter { y <= $0.y * RigShapes.su + 4 && $0.y * RigShapes.su + 4 < y + 5 }
                g.paint(band, RigPalette.featShade, onlyOver: [RigPalette.feat])
            }
        }
        if r.body == .egg {
            g.paint(RigShapes.ellipse(hx, hy + 12, 62, 46), RigPalette.sec, onlyOver: fur)
        }
        if !s.merged {
            g.shadeBottom(s.head, fill: RigPalette.fur, shade: RigPalette.furShade)
        }
    }

    static func eyeRows(_ r: PetRecipe, _ state: RigPose.Eyes) -> [String] {
        eyeStates[state] ?? eyeShapes[r.eyes] ?? ["eee"]
    }

    static func drawFace(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        let cx = RigShapes.floorDiv(f.hx, RigShapes.su)
        var top = RigShapes.floorDiv(f.hy, RigShapes.su) - 2
        let frog = r.ears == .frog
        if frog { top -= 5 }
        if r.body == .blob { top += 1 }
        let states: [RigPose.Eyes] = p.eyes == .wink ? [.open, .happy] : [p.eyes, p.eyes]
        for (side, state) in zip([-1, 1], states) {
            let rows = eyeRows(r, state)
            let w = rows[0].count
            var x = side < 0 ? cx - 6 : cx + 3
            if w == 2 { x = side < 0 ? cx - 5 : cx + 3 }
            if w == 4 { x = side < 0 ? cx - 7 : cx + 3 }
            if frog { x = side < 0 ? cx - 7 : cx + 4 }
            let y = top - (rows.count == 4 ? 1 : 0)
            g.stamp(rows, x, y)
        }
        if r.cheeks != .none && !frog {
            let glyph: [String]
            switch r.cheeks {
            case .round: glyph = ["cc", "cc"]
            case .heart: glyph = ["c.c", ".c."]
            default: glyph = ["cc"]
            }
            let gw = glyph[0].count
            g.stamp(glyph, cx - 9 - (gw - 2), top + 3)
            g.stamp(glyph, cx + 7, top + 3)
        } else if frog && r.cheeks != .none {
            g.stamp(["cc"], cx - 9, top + 7)
            g.stamp(["cc"], cx + 7, top + 7)
        }
        drawMouth(&g, r, p, cx, frog ? top + 7 : top + 2)
    }

    static func drawMouth(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ cx: Int, _ y: Int) {
        let m = p.mouth?.rawValue ?? r.mouth.rawValue
        let catMouth = r.mouth == .cat
        if r.mouth == .beak {
            let open = p.mouth == .open || p.mouth == .yawn || p.mouth == .chomp
            g.stamp(open ? [".ff.", "f..f", ".FF."] : [".ff.", "fFFf"], cx - 2, y)
            return
        }
        switch m {
        case "cat": g.stamp([".nn.", "o..o", ".oo."], cx - 2, y)
        case "smile": g.stamp(catMouth ? [".nn.", "....", "o..o", ".oo."] : ["o..o", ".oo."], cx - 2, y)
        case "fang": g.stamp(["o..o", ".oo.", ".g.."], cx - 2, y + 1)
        case "wide": g.stamp(["o......o", ".oooooo."], cx - 4, y)
        case "tiny": g.stamp(["o.o", ".o."], cx - 2, y + 1)
        case "open": g.stamp(catMouth ? [".nn.", "oNNo", ".oo."] : ["oNNo", ".oo."], cx - 2, y)
        case "chomp": g.stamp(catMouth ? [".nn.", ".oo."] : ["oooo"], cx - 2, y + 1)
        case "yawn": g.stamp([".oo.", "oNNo", "oNNo", ".oo."], cx - 2, y)
        default: break
        }
    }

    static let armHands: [RigPose.Paws: [(Int, Int)?]] = [
        .up: [(-64, -70), (64, -70)],
        .left: [(-64, -70), nil],
        .right: [nil, (64, -70)],
        .wave1: [nil, (74, -78)],
        .wave2: [nil, (90, -58)],
        .hold: [(-18, -32), (18, -32)],
        .cheer1: [(-72, -50), (72, -50)],
        .cheer2: [(-60, -90), (60, -90)],
        .run1: [(-62, -34), (54, 4)],
        .run2: [(-54, 4), (62, -34)],
    ]

    /// Arms show only when they leave the body: a capsule from the shoulder.
    static func drawArms(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        if r.body == .blob || p.paws == .down || (r.body == .ghost && p.paws == .hold) { return }
        let col = r.pattern == .socks || r.pattern == .mask ? RigPalette.sec : RigPalette.fur
        let hands = armHands[p.paws] ?? []
        for (side, hand) in zip([-1, 1], hands) {
            guard let hand else { continue }
            let shoulder = (f.bx + side * 34, f.by - 22)
            g.part(RigShapes.capsule([shoulder, (f.bx + hand.0, f.by + hand.1)], 8), col)
        }
    }

    static func drawAccessories(_ g: inout RigCanvas, _ r: PetRecipe, _ p: RigPose, _ f: Geometry) {
        let hx = f.hx, hy = f.hy
        let cx = RigShapes.floorDiv(hx, RigShapes.su), top = RigShapes.floorDiv(hy, RigShapes.su)
        for a in r.accessories {
            switch a {
            case .bow:
                g.stamp([".o...o.", "oio.oio", "oiiIiio", "oio.oio", ".o...o."], cx + 4, top - 9)
            case .crown:
                g.stampOutlined(["y.y.y", "yyyyy", "yhyhy", "yyyyy"], cx - 2, top - 10)
            case .cap:
                let m = RigShapes.ellipse(hx, hy - 50, 56, 22).intersection(RigShapes.rect(hx - 60, hy - 80, hx + 60, hy - 46))
                g.part(m, RigPalette.item)
                g.part(RigShapes.rect(hx - 8, hy - 50, hx + 70, hy - 42), RigPalette.itemShade)
                g.set(cx, top - 9, RigPalette.shine)
            case .heartGlasses:
                let ey = top - 2
                for x0 in [cx - 7, cx + 2] {
                    g.stamp(["hh.hh", "hhhhh", ".hhh.", "..h.."], x0, ey - 1)
                }
                for x in (cx - 2)..<(cx + 2) {
                    g.set(x, ey, RigPalette.out)
                }
            case .scarf:
                let m = RigShapes.rect(f.bx - 46, f.by - 36, f.bx + 46, f.by - 22)
                    .intersection(RigShapes.ellipse(f.bx, f.by - 28, 48, 14))
                g.part(m, RigPalette.item)
                g.part(RigShapes.rect(f.bx + 14, f.by - 26, f.bx + 30, f.by + 6), RigPalette.item)
                for x in stride(from: f.bx - 40, to: f.bx + 46, by: 16) {
                    g.paint(RigShapes.rect(x, f.by - 36, x + 6, f.by - 22), RigPalette.itemShade,
                            onlyOver: [RigPalette.item])
                }
            case .headphones:
                let band = RigShapes.capsule([(hx - 80, hy - 10), (hx - 60, hy - 58), (hx, hy - 72),
                                              (hx + 60, hy - 58), (hx + 80, hy - 10)], 4)
                g.part(band, RigPalette.itemShade)
                for side in [-1, 1] {
                    g.part(RigShapes.ellipse(hx + side * 82, hy - 2, 11, 18), RigPalette.item)
                }
            }
        }
    }
}
