import Foundation

/// The small shared objects of the activities (laptop, book, plate...).
public enum DayProp: String, Codable, CaseIterable, Hashable, Sendable {
    case pillow, sun, mug, laptop, book, dumbbell, bike, ring, parasol, bags, plate, cookie, pan, glass, tv
    case car, train, plane, discoBall, mat, gamepad, sleepMask, headphones, flower, basket
}

/// Worn on top of any activity: the weather and the festivities.
public enum DayWear: String, Codable, CaseIterable, Hashable, Sendable {
    // Weather.
    case umbrella, sunglasses, winterHat, snow
    // Festivities and seasons.
    case santaHat, partyHat, carnivalMask, hearts, bunnyEars, witchHat, birthdayCrown
    // The phone: headphones without music, the bowl while it sleeps on the charger.
    case headphones, bowl
}

/// Draws props and worn things on any pet's frames (rig, photo, hand-drawn):
/// tiny pattern sprites in a shared palette added after the pet's own, so
/// they cost a few bytes and nothing in the Live Activity's payload.
public enum DayDressing {
    /// The shared colours, added after the pet's palette.
    static let colors: [Character: UInt32] = [
        "k": 0x4A3B4F, "w": 0xFFFFFF, "g": 0xC9C9D6, "d": 0x6E6E80, "r": 0xFF6B6B, "p": 0xFF9EC4,
        "o": 0xFFB066, "y": 0xFFE070, "l": 0xA8DCFF, "b": 0x5B8DEF, "n": 0xB07A4A, "c": 0xF7E3C0,
        "m": 0x7CCB7C, "v": 0xB48CFF,
    ]
    static let order: [Character] = ["k", "w", "g", "d", "r", "p", "o", "y", "l", "b", "n", "c", "m", "v"]

    enum Anchor { case right, left, under, topLeft, topRight, top }

    struct Pattern {
        var rows: [String]
        var anchor: Anchor
        /// Behind the pet: only on transparent pixels.
        var behind = false
    }

    static func pattern(_ prop: DayProp) -> Pattern? {
        switch prop {
        case .pillow: Pattern(rows: [".kkkkkkkkkkkk.", "kwwwwwwwwwwwwk", ".kkkkkkkkkkkk."], anchor: .under, behind: true)
        case .sun: Pattern(rows: ["y.y.y", ".yyy.", "yyyyy", ".yyy.", "y.y.y"], anchor: .topLeft, behind: true)
        case .mug: Pattern(rows: ["kkkk.", "kwwkk", "kwwkk", "kwwk.", ".kk.."], anchor: .right)
        case .laptop:
            Pattern(rows: ["..kkkkkk..", "..kggggk..", "..kgllgk..", "..kggggk..", "kkkkkkkkkk", "kddddddddk"],
                    anchor: .under)
        case .book: Pattern(rows: ["kkkkkkkk", "kwwkkwwk", "kwwkkwwk", "kbbbbbbk"], anchor: .under)
        case .dumbbell: Pattern(rows: ["dd.....dd", "ddkkkkkdd", "dd.....dd"], anchor: .right)
        case .bike: Pattern(rows: [".kk......kk.", "k..k.rr.k..k", "k..krrrrk..k", ".kk......kk."], anchor: .under)
        case .ring:
            Pattern(rows: ["..pwpwpwpwpwpw..", ".pwpwpwpwpwpwpw.", "llllllllllllllll", "bllbllbllbllbllb"],
                    anchor: .under)
        case .parasol:
            Pattern(rows: ["..rrwrr..", ".rwrrwrr.", "rrwrrwrrr", "....k....", "....k....", "....k....",
                           "....k....", "....k...."], anchor: .left, behind: true)
        case .bags: Pattern(rows: [".kk..kk.", "k..kk..k", "ppppvvvv", "ppppvvvv", "ppppvvvv"], anchor: .right)
        case .plate: Pattern(rows: ["...ono....", ".wwwwwwww.", "..kkkkkk.."], anchor: .under)
        case .cookie: Pattern(rows: [".nn.", "nkno", "onnn", ".nn."], anchor: .right)
        case .pan: Pattern(rows: ["kkkkk....", "kddddkkkk", ".kkk....."], anchor: .right)
        case .glass: Pattern(rows: ["kooook", ".kook.", "..kk..", "..kk..", ".kkkk."], anchor: .right)
        case .tv:
            Pattern(rows: ["kkkkkkkk", "kllllllk", "klbblllk", "kllllllk", "kkkkkkkk", ".k....k."], anchor: .left)
        case .car:
            Pattern(rows: ["bbbbbbbbbbbbbbbb", "ybbbbbbbbbbbbbbr", "bbbbbbbbbbbbbbbb", ".kkk......kkk..."],
                    anchor: .under)
        case .train:
            Pattern(rows: [".kkkkkk.", "kbbbbbbk", "kbllllbk", "kbllllbk", "kbbbbbbk", ".kk..kk."], anchor: .left,
                    behind: true)
        case .plane: Pattern(rows: ["...kk....", "k..kwk...", "kwwwwwwwk", "...kwk...", "...kk...."], anchor: .topLeft,
                             behind: true)
        case .discoBall: Pattern(rows: ["..k..", "..k..", ".www.", "wgwgw", ".wgw."], anchor: .top, behind: true)
        case .mat: Pattern(rows: ["vvvvvvvvvvvvvvvvvvvv", "kkkkkkkkkkkkkkkkkkkk"], anchor: .under, behind: true)
        case .gamepad: Pattern(rows: [".dddddd.", "dwddddrd", "dddddddd", "dd....dd"], anchor: .under)
        case .flower: Pattern(rows: [".pp.", "pyyp", ".pp.", "..m.", ".mm.", "..m."], anchor: .right)
        case .basket: Pattern(rows: [".kkkkk.", "k.....k", "nnnnnnn", "ncncncn", ".nnnnn."], anchor: .right)
        case .sleepMask, .headphones: nil
        }
    }

    /// `art` with the activity's object (on its animation) and the worn things (on every clip).
    public static func dress(_ art: PetArtwork, activity: DayActivity?, wear: [DayWear],
                             accessories: [PetAccessory] = []) -> PetArtwork {
        let prop = activity?.prop
        guard prop != nil || !wear.isEmpty || !accessories.isEmpty else { return art }
        let first = art.palette.count
        guard first + order.count <= 256 else { return art }
        var index: [Character: UInt8] = [:]
        for (i, c) in order.enumerated() { index[c] = UInt8(first + i) }
        let palette = art.palette + order.map { RGBA(hex: colors[$0]! << 8 | 0xFF) }
        var clips: [PetAnimationKind: PetAnimationClip] = [:]
        for (kind, clip) in art.clips {
            let withProp = kind == activity?.animation ? prop : nil
            let frames = clip.frames.enumerated().map { step, frame in
                dressed(frame, prop: withProp, wear: wear, eye: art.roles.eye, index: index, step: step,
                        accessories: accessories)
            }
            clips[kind] = PetAnimationClip(kind: kind, frames: frames, face: clip.face, fps: clip.fps)
        }
        var out = PetArtwork(palette: palette, frameSize: art.frameSize, clips: clips)
        out.roles = art.roles
        return out
    }

    /// The accessories of a "Model + colours" pet, on every frame.
    public static func accessorize(_ art: PetArtwork, _ accessories: [PetAccessory]) -> PetArtwork {
        dress(art, activity: nil, wear: [], accessories: accessories)
    }

    static func dressed(_ frame: PixelSprite, prop: DayProp?, wear: [DayWear], eye: Int,
                        index: [Character: UInt8], step: Int, accessories: [PetAccessory] = []) -> PixelSprite {
        guard let box = frame.opaqueBounds else { return frame }
        var s = frame
        let pet = frame
        func put(_ rows: [String], _ x0: Int, _ y0: Int, behind: Bool = false) {
            for (dy, row) in rows.enumerated() {
                for (dx, ch) in row.enumerated() {
                    guard let c = index[ch] else { continue }
                    let x = x0 + dx, y = y0 + dy
                    if behind && pet[x, y] != 0 { continue }
                    s[x, y] = c
                }
            }
        }
        // Where the eyes and the head are.
        var eyes: [PixelPoint] = []
        for y in box.y..<(box.y + box.height) {
            for x in box.x..<(box.x + box.width) where Int(pet[x, y]) == eye { eyes.append(PixelPoint(x: x, y: y)) }
        }
        let cx = eyes.isEmpty ? box.x + box.width / 2 : (eyes.map(\.x).min()! + eyes.map(\.x).max()!) / 2
        var top = box.y
        for y in box.y..<(box.y + box.height) where pet[cx, y] != 0 {
            top = y
            break
        }
        let eyeTop = eyes.map(\.y).min() ?? (top + 6), eyeBottom = eyes.map(\.y).max() ?? (top + 8)
        let eyeLeft = eyes.map(\.x).min() ?? (cx - 5), eyeRight = eyes.map(\.x).max() ?? (cx + 5)
        let w = frame.width, h = frame.height

        func headphones() {
            for x in (cx - 7)...(cx + 7) { s[x, max(0, top - 1)] = index["k"]! }
            put(["pp", "pp", "pp"], eyeLeft - 4, eyeTop - 1)
            put(["pp", "pp", "pp"], eyeRight + 3, eyeTop - 1)
        }
        if let prop {
            switch prop {
            case .sleepMask:
                for y in (eyeTop - 1)...(eyeBottom + 1) {
                    for x in (eyeLeft - 2)...(eyeRight + 2) { s[x, y] = index["v"]! }
                }
                for x in (eyeLeft - 2)...(eyeRight + 2) { s[x, eyeTop - 2] = index["k"]! }
            case .headphones:
                headphones()
            default:
                if let p = pattern(prop) {
                    let pw = p.rows.map(\.count).max() ?? 0, ph = p.rows.count
                    let bottom = box.y + box.height
                    var x0 = 0, y0 = 0
                    switch p.anchor {
                    case .right:
                        x0 = min(w - pw, box.x + box.width - 3)
                        y0 = bottom - ph
                    case .left:
                        x0 = max(0, box.x - pw + 3)
                        y0 = bottom - ph
                    case .under:
                        x0 = box.x + box.width / 2 - pw / 2
                        y0 = min(h - ph, bottom - ph + 1)
                    case .topLeft:
                        break
                    case .topRight:
                        x0 = w - pw
                    case .top:
                        x0 = cx - pw / 2
                    }
                    put(p.rows, x0, y0, behind: p.behind)
                    if prop == .discoBall {
                        // Coloured lights around, moving with the beat.
                        let lights: [(Int, Int, Character)] = [(2, 6, "p"), (28, 4, "l"), (5, 13, "y"), (27, 12, "m"),
                                                               (1, 20, "v"), (30, 19, "o")]
                        for (i, light) in lights.enumerated() where (i + step) % 2 == 0 {
                            put([String(light.2)], light.0, light.1, behind: true)
                        }
                    }
                }
            }
        }
        for item in accessories {
            switch item {
            case .bow: put(["pp.pp", "pprpp", "pp.pp"], min(cx + 3, w - 5), max(0, top - 1))
            case .cap: put(["...bbbbb...", "..bbbbbbb..", "lllllllllll"], cx - 5, max(0, top - 2))
            case .crown: put(["y.y.y", "yyyyy", "yryry"], cx - 2, max(0, top - 2))
            case .heartGlasses:
                if !eyes.isEmpty {
                    for x in (eyeLeft - 1)...(eyeRight + 1) {
                        s[x, eyeTop - 1] = index["p"]!
                        s[x, eyeBottom + 1] = index["p"]!
                    }
                }
            case .scarf:
                let y0 = min(h - 2, eyeBottom + 5)
                for x in 0..<w where pet[x, y0] != 0 {
                    s[x, y0] = index["r"]!
                    if pet[x, y0 + 1] != 0 { s[x, y0 + 1] = index["r"]! }
                }
            case .headphones:
                headphones()
            }
        }
        for item in wear {
            switch item {
            case .umbrella:
                put([".lllll.", "lllllll", "...k...", "...k..."], min(w - 7, cx + 4), max(0, top - 6), behind: true)
            case .sunglasses:
                if !eyes.isEmpty {
                    for y in eyeTop...max(eyeTop + 1, eyeBottom) {
                        for x in (eyeLeft - 1)...(eyeRight + 1) { s[x, y] = index["k"]! }
                    }
                    s[eyeLeft, eyeTop] = index["w"]!
                }
            case .winterHat:
                put(["...w...", "..rrr..", ".rrrrr.", "wwwwwww"], cx - 3, max(0, top - 3))
            case .snow:
                let flakes = [(3, 2), (11, 5), (24, 3), (29, 9), (6, 11), (18, 1), (27, 17), (2, 18)]
                for (i, f) in flakes.enumerated() {
                    put(["w"], f.0, (f.1 + step + i) % 24, behind: true)
                }
            case .santaHat:
                put(["......w", ".....r.", "...rrr.", "..rrrr.", "wwwwwww"], cx - 3, max(0, top - 4))
            case .partyHat:
                put(["..y..", "..p..", ".plp.", ".lpl.", "plplp"], cx - 2, max(0, top - 4))
                let streamers = [(2, 3, "y"), (28, 5, "p"), (4, 9, "l"), (29, 12, "m")]
                for (i, st) in streamers.enumerated() where (i + step) % 2 == 0 {
                    put([String(st.2)], st.0, st.1, behind: true)
                }
            case .carnivalMask:
                if !eyes.isEmpty {
                    for x in (eyeLeft - 2)...(eyeRight + 2) {
                        s[x, eyeTop - 1] = index["v"]!
                        s[x, eyeBottom + 1] = index["p"]!
                    }
                    s[eyeLeft - 2, eyeTop] = index["v"]!
                    s[eyeRight + 2, eyeTop] = index["v"]!
                }
            case .hearts:
                let spots = [(2, 4), (27, 6), (4, 16)]
                for (i, p) in spots.enumerated() where (i + step) % 3 != 2 {
                    put(["p.p", "ppp", ".p."], p.0, p.1, behind: true)
                }
            case .bunnyEars:
                put(["w...w", "wp.wp", "wp.wp", "wp.wp"], cx - 2, max(0, top - 4))
            case .witchHat:
                put(["...k...", "..kvk..", "..kkk..", ".kkkkk.", "kkkkkkk"], cx - 3, max(0, top - 4))
            case .birthdayCrown:
                put(["y.y.y", "yyyyy", "yryby"], cx - 2, max(0, top - 2))
            case .headphones:
                headphones()
            case .bowl:
                // Beside the pet lying down, on the floor line.
                put([".nnnn.", "kooook", "kbbbbk", ".kkkk."], max(0, box.x - 5), min(h - 4, box.y + box.height - 4),
                    behind: true)
            }
        }
        return s
    }
}
