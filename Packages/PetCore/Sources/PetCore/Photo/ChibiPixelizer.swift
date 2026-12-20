import Foundation

/// Where the head and the eyes are in the cut-out photo (image pixels,
/// top-left origin), from Vision's body pose (animals) or human pose.
public struct PhotoPose: Hashable, Sendable {
    public var headX: Double
    public var headY: Double
    /// Roughly half the head's width.
    public var headRadius: Double
    /// The eye centres, left to right in the image, when found.
    public var eyes: [PhotoPoint]

    public init(headX: Double, headY: Double, headRadius: Double, eyes: [PhotoPoint] = []) {
        self.headX = headX
        self.headY = headY
        self.headRadius = headRadius
        self.eyes = eyes
    }

    /// From the eyes alone: the head is about 2.5 eye-distances wide.
    public init?(eyes: [PhotoPoint]) {
        guard eyes.count == 2 else { return nil }
        let d = hypot(eyes[1].x - eyes[0].x, eyes[1].y - eyes[0].y)
        guard d > 1 else { return nil }
        self.init(headX: (eyes[0].x + eyes[1].x) / 2, headY: (eyes[0].y + eyes[1].y) / 2 + d * 0.15,
                  headRadius: d * 1.25, eyes: eyes.sorted { $0.x < $1.x })
    }
}

public struct PhotoPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// The choices behind one "Pixel from the photo" card: "More variants"
/// changes them.
public struct PixelizeOptions: Hashable, Sendable {
    /// Photo colours kept (fixed ones excluded: outline, eye, shine, blush).
    public var colors = 10
    /// Head made bigger (chibi) and body made shorter, before shrinking.
    public var headScale = 1.3
    public var bodyScale = 0.8
    /// Longest side of the drawing in pixels, outline excluded.
    public var side = 26
    /// Share of the bottom of the photo left out (paws cut by the frame...).
    public var trimBottom = 0.0
    public var seed: UInt64 = 7

    public init(colors: Int = 10, headScale: Double = 1.3, bodyScale: Double = 0.8, side: Int = 26,
                trimBottom: Double = 0, seed: UInt64 = 7) {
        self.colors = colors
        self.headScale = headScale
        self.bodyScale = bodyScale
        self.side = side
        self.trimBottom = trimBottom
        self.seed = seed
    }

    /// The first card, then the variants of "More variants" (`round` 1, 2...).
    public static func variants(round: Int, count: Int = 3) -> [PixelizeOptions] {
        if round == 0 {
            return [PixelizeOptions(),
                    PixelizeOptions(colors: 8, headScale: 1.42, bodyScale: 0.74, side: 25, seed: 11),
                    PixelizeOptions(colors: 11, headScale: 1.2, bodyScale: 0.86, side: 26, trimBottom: 0.06, seed: 23)]
                .prefix(count).map { $0 }
        }
        var rng = SplitMix64(seed: UInt64(round) &* 0x9E37_79B9 &+ 17)
        return (0..<count).map { _ in
            PixelizeOptions(colors: 8 + Int(rng.next() % 4), headScale: rng.double(in: 1.15...1.48),
                            bodyScale: rng.double(in: 0.7...0.9), side: 24 + Int(rng.next() % 3),
                            trimBottom: rng.double(in: 0...0.12), seed: rng.next() | 1)
        }
    }
}

/// "Pixel from the photo", closer to the hand-drawn pets: chibi proportions
/// (bigger head, shorter body), each pixel the dominant colour of its cell
/// among 8-11 colours found with k-means in Oklab (a perceptual Lab space),
/// so markings stay; lone pixels and holes cleaned, a 1 px outline in a dark
/// tone of the fur, kawaii 2 x 3 eyes with a shine where the real ones are
/// (in their colour when it is a clear blue, green or amber).
public enum ChibiPixelizer {
    public static func pixelate(_ image: RGBAImage, species: PetSpecies, pose: PhotoPose?,
                                options: PixelizeOptions = PixelizeOptions()) -> PixelPet? {
        guard var bounds = image.opaqueBounds else { return nil }
        if options.trimBottom > 0 {
            bounds.height = max(4, Int(Double(bounds.height) * (1 - options.trimBottom)))
        }
        let warp = Warp(bounds: bounds, pose: pose, options: options)
        let scale = max(warp.width, warp.height) / Double(options.side)
        let w = max(1, min(options.side, Int((warp.width / scale).rounded())))
        let h = max(1, min(options.side, Int((warp.height / scale).rounded())))

        // 1. Samples of every cell, in the chibi drawing, read back in the photo.
        let n = max(2, min(6, Int(scale.rounded())))
        var samples = [[Oklab]](repeating: [], count: w * h)
        var coverage = [Double](repeating: 0, count: w * h)
        for ty in 0..<h {
            for tx in 0..<w {
                var opaque: [Oklab] = []
                for sy in 0..<n {
                    for sx in 0..<n {
                        let cx = warp.left + (Double(tx) + (Double(sx) + 0.5) / Double(n)) * scale
                        let cy = warp.top + (Double(ty) + (Double(sy) + 0.5) / Double(n)) * scale
                        let (px, py) = warp.source(cx, cy)
                        guard py < Double(bounds.y + bounds.height) else { continue }
                        let c = image[Int(px), Int(py)]
                        if c.a >= 128 { opaque.append(Oklab(c)) }
                    }
                }
                coverage[ty * w + tx] = Double(opaque.count) / Double(n * n)
                samples[ty * w + tx] = opaque
            }
        }
        var solid = coverage.map { $0 >= 0.45 }
        solid = PhotoPixelizer.tidy(solid, w, h)
        solid = fillHoles(solid, w, h)
        guard solid.contains(true) else { return nil }

        // 2. Palette: k-means on the samples (at most ~4000), the fur first.
        var points: [Oklab] = []
        for i in solid.indices where solid[i] { points += samples[i] }
        if points.count > 4000 {
            let step = Double(points.count) / 4000
            points = (0..<4000).map { points[Int(Double($0) * step)] }
        }
        guard !points.isEmpty else { return nil }
        let k = max(3, min(11, options.colors))
        let groups = KMeans.cluster(points, k: k, seed: options.seed)
        let centers = groups.centers

        // 3. Each pixel: the colour most of its samples are closest to.
        var label = [Int](repeating: -1, count: w * h)
        for i in solid.indices where solid[i] {
            var votes = [Int](repeating: 0, count: centers.count)
            let cell = samples[i].isEmpty ? neighbourSamples(samples, i, w, h) : samples[i]
            for s in cell { votes[nearest(s, centers)] += 1 }
            label[i] = votes.indices.max { votes[$0] < votes[$1] } ?? 0
        }
        label = smooth(label, w, h)

        // 4. Colours: kawaii photo colours, dark-fur outline, eyes, shine, blush.
        let kawaii = centers.map(\.kawaii)
        let fur = kawaii[0]
        let dark = fur.l < 0.55
        let outline = Oklab(l: max(0.27, min(0.36, fur.l * 0.42)), chroma: min(0.08, fur.chroma * 0.9 + 0.015),
                            hue: fur.chroma < 0.025 ? 320 : fur.hue).rgba.rgb
        let eyeColor = realEyeColor(image, pose?.eyes ?? []) ?? (dark ? 0xFFDB7A : 0x3A2A4C)
        let colors = [outline] + kawaii.map(\.rgba.rgb) + [eyeColor, 0xFFFFFF, 0xFF8FB1]

        // 5. Into the frame, centred, standing on the bottom row but one; outline.
        let frame = PixelPetRig.frameSize
        let ox = (frame.width - w) / 2, oy = frame.height - 2 - h
        var sprite = PixelSprite(width: frame.width, height: frame.height)
        for y in 0..<h {
            for x in 0..<w where label[y * w + x] >= 0 { sprite[ox + x, oy + y] = UInt8(label[y * w + x] + 2) }
        }
        let body = sprite
        for y in 0..<frame.height {
            for x in 0..<frame.width where body[x, y] == 0 {
                if body[x - 1, y] > 1 || body[x + 1, y] > 1 || body[x, y - 1] > 1 || body[x, y + 1] > 1 {
                    sprite[x, y] = PixelPet.outline
                }
            }
        }

        // 6. Eyes (2 x 3, shine) where the real ones are, blush and a little mouth.
        let mapped = (pose?.eyes ?? []).map { e -> PixelPoint in
            let (cx, cy) = warp.chibi(e.x, e.y)
            return PixelPoint(x: ox + Int(((cx - warp.left) / scale).rounded(.down)),
                              y: oy + Int(((cy - warp.top) / scale).rounded(.down)))
        }
        let eyeWidth = w >= 12 ? 2 : 1
        let spots = PhotoPixelizer.eyeSpots(body, found: mapped, width: eyeWidth)
        var pet = PixelPet(species: species, colors: colors, sprite: sprite, eyes: spots, eyeWidth: eyeWidth)
        PixelPetRig.drawEyes(&sprite, pet, .open)
        PhotoPixelizer.drawBlush(&sprite, pet)
        PhotoPixelizer.drawMouth(&sprite, pet, dark: dark)
        pet = PixelPet(species: species, colors: colors, sprite: sprite, eyes: spots, eyeWidth: eyeWidth)
        return pet
    }

    /// Another photo of the same pet (from the side, lying down) as a pose of
    /// `pet`: its own shape in `pet`'s colours, eyes open or closed.
    public static func pose(_ image: RGBAImage, of pet: PixelPet, pose: PhotoPose?, closedEyes: Bool,
                            side: Int = 26) -> PixelSprite? {
        guard let made = pixelate(image, species: pet.species, pose: pose,
                                  options: PixelizeOptions(colors: max(3, pet.colors.count - 4), headScale: 1.2,
                                                           bodyScale: 0.9, side: side)),
              var sprite = made.sprite else { return nil }
        // Repaint with the base pet's colours (nearest), keeping the roles.
        let mine = made.colors.map { Oklab(RGBA(hex: $0 << 8 | 0xFF)) }
        let theirs = pet.colors.map { Oklab(RGBA(hex: $0 << 8 | 0xFF)) }
        let photoColors = Array(2..<max(2, Int(pet.eye)))
        var map = [UInt8](repeating: 0, count: mine.count + 1)
        for (i, c) in mine.enumerated() {
            let index = UInt8(i + 1)
            if index == PixelPet.outline { map[Int(index)] = PixelPet.outline
            } else if index == made.eye { map[Int(index)] = pet.eye
            } else if index == made.shine { map[Int(index)] = pet.shine
            } else if index == made.blush { map[Int(index)] = pet.blush
            } else {
                let best = photoColors.min { theirs[$0 - 1].distance2(c) < theirs[$1 - 1].distance2(c) } ?? 2
                map[Int(index)] = UInt8(best)
            }
        }
        for y in 0..<sprite.height {
            for x in 0..<sprite.width where sprite[x, y] != 0 { sprite[x, y] = map[Int(sprite[x, y])] }
        }
        if closedEyes {
            let closed = PixelPet(species: pet.species, colors: pet.colors, sprite: sprite, eyes: made.eyes,
                                  eyeWidth: made.eyeWidth)
            PixelPetRig.drawEyes(&sprite, closed, .closed)
        }
        return sprite
    }

    // MARK: Chibi warp

    /// The head grows by `headScale` around the neck, the body below it
    /// shrinks to `bodyScale`: chibi coordinates <-> photo coordinates.
    struct Warp {
        let neck: Double, headX: Double, s: Double, k: Double
        let left: Double, top: Double, width: Double, height: Double

        init(bounds: PixelRect, pose: PhotoPose?, options: PixelizeOptions) {
            let x0 = Double(bounds.x), x1 = Double(bounds.x + bounds.width)
            let y0 = Double(bounds.y), y1 = Double(bounds.y + bounds.height)
            let head = pose ?? PhotoPose(headX: (x0 + x1) / 2, headY: y0 + (y1 - y0) * 0.3,
                                         headRadius: min(x1 - x0, y1 - y0) * 0.33)
            // Without a pose the head is a guess: a milder chibi.
            let strength = pose == nil ? 0.5 : 1.0
            s = 1 + (options.headScale - 1) * strength
            k = 1 - (1 - options.bodyScale) * strength
            headX = head.headX
            neck = min(y1, max(y0, head.headY + head.headRadius * 0.95))
            let l = min(x0, headX - (headX - x0) * s), r = max(x1, headX + (x1 - headX) * s)
            let t = neck - (neck - y0) * s, b = neck + (y1 - neck) * k
            left = l
            top = t
            width = max(1, r - l)
            height = max(1, b - t)
        }

        /// Photo point shown at chibi point (x, y).
        func source(_ x: Double, _ y: Double) -> (Double, Double) {
            if y < neck { return (headX + (x - headX) / s, neck + (y - neck) / s) }
            return (x, neck + (y - neck) / k)
        }

        /// Where photo point (x, y) lands in the chibi drawing.
        func chibi(_ x: Double, _ y: Double) -> (Double, Double) {
            if y < neck { return (headX + (x - headX) * s, neck + (y - neck) * s) }
            return (x, neck + (y - neck) * k)
        }
    }

    // MARK: Clean-up

    static func nearest(_ c: Oklab, _ centers: [Oklab]) -> Int {
        var best = 0, bestD = Double.infinity
        for (j, center) in centers.enumerated() {
            let d = c.distance2(center)
            if d < bestD {
                bestD = d
                best = j
            }
        }
        return best
    }

    static func neighbourSamples(_ samples: [[Oklab]], _ i: Int, _ w: Int, _ h: Int) -> [Oklab] {
        let x = i % w, y = i / w
        var out: [Oklab] = []
        for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where nx >= 0 && ny >= 0 && nx < w && ny < h {
            out += samples[ny * w + nx]
        }
        return out
    }

    /// Transparent pixels the outside cannot reach become solid (no holes).
    static func fillHoles(_ solid: [Bool], _ w: Int, _ h: Int) -> [Bool] {
        var outside = [Bool](repeating: false, count: w * h)
        var stack: [Int] = []
        for x in 0..<w {
            stack.append(x)
            stack.append((h - 1) * w + x)
        }
        for y in 0..<h {
            stack.append(y * w)
            stack.append(y * w + w - 1)
        }
        while let i = stack.popLast() {
            guard !solid[i], !outside[i] else { continue }
            outside[i] = true
            let x = i % w, y = i / w
            if x > 0 { stack.append(i - 1) }
            if x < w - 1 { stack.append(i + 1) }
            if y > 0 { stack.append(i - w) }
            if y < h - 1 { stack.append(i + w) }
        }
        return solid.indices.map { solid[$0] || !outside[$0] }
    }

    /// A pixel unlike all four neighbours takes their most common colour.
    static func smooth(_ label: [Int], _ w: Int, _ h: Int) -> [Int] {
        var out = label
        for y in 0..<h {
            for x in 0..<w {
                let me = label[y * w + x]
                guard me >= 0 else { continue }
                var around: [Int] = []
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
                where nx >= 0 && ny >= 0 && nx < w && ny < h && label[ny * w + nx] >= 0 {
                    around.append(label[ny * w + nx])
                }
                guard around.count >= 3, !around.contains(me) else { continue }
                var counts: [Int: Int] = [:]
                for a in around { counts[a, default: 0] += 1 }
                if let top = counts.max(by: { $0.value < $1.value }), top.value >= 2 { out[y * w + x] = top.key }
            }
        }
        return out
    }

    // MARK: Eyes

    /// The real eyes' colour, if it is a clear blue, green or amber (else nil:
    /// the kawaii dark eyes).
    static func realEyeColor(_ image: RGBAImage, _ eyes: [PhotoPoint]) -> UInt32? {
        guard eyes.count == 2 else { return nil }
        let d = hypot(eyes[1].x - eyes[0].x, eyes[1].y - eyes[0].y)
        let r = max(1, Int(d * 0.08))
        var found: [Oklab] = []
        for e in eyes {
            for dy in -r...r {
                for dx in -r...r {
                    let c = image[Int(e.x) + dx, Int(e.y) + dy]
                    if c.a >= 128 { found.append(Oklab(c)) }
                }
            }
        }
        // The iris: the coloured samples, neither the pupil nor the shine.
        let iris = found.filter { $0.l > 0.35 && $0.l < 0.85 && $0.chroma > 0.05 }
        guard iris.count >= max(4, found.count / 4) else { return nil }
        let l = iris.map(\.l).reduce(0, +) / Double(iris.count)
        let a = iris.map(\.a).reduce(0, +) / Double(iris.count)
        let b = iris.map(\.b).reduce(0, +) / Double(iris.count)
        let mean = Oklab(l: l, a: a, b: b)
        let hue = mean.hue
        let blue = (200...275).contains(hue), green = (120...185).contains(hue), amber = (55...100).contains(hue)
        guard blue || green || amber, mean.chroma > 0.05 else { return nil }
        return Oklab(l: min(0.72, max(0.5, l)), chroma: min(0.16, mean.chroma * 1.3), hue: hue).rgba.rgb
    }
}
