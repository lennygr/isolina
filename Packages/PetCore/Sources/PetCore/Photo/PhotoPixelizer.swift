import Foundation

/// "Pixelate": the cut-out photo becomes a small sprite in the pets' style.
/// It is shrunk to the sprite grid (the colours of each cell averaged), its
/// colours grouped with k-means and made kawaii, then it gets an outline,
/// big shiny eyes (where Vision found them, else where a face usually is) and
/// blush.
public enum PhotoPixelizer {
    /// Height or width of the drawing inside the frame, outline excluded.
    public static let side = 24
    /// Photo colours kept (fur first).
    static let colorCount = 4

    /// - Parameters:
    ///   - image: the cut-out photo (transparent background).
    ///   - eyes: eye centres in `image` pixels (top-left origin), if Vision found them.
    public static func pixelate(_ image: RGBAImage, species: PetSpecies, eyes: [(x: Double, y: Double)] = [])
        -> PixelPet? {
        guard let bounds = image.opaqueBounds else { return nil }
        let scale = Double(max(bounds.width, bounds.height)) / Double(side)
        let w = max(1, min(side, Int((Double(bounds.width) / scale).rounded())))
        let h = max(1, min(side, Int((Double(bounds.height) / scale).rounded())))

        // 1. Shrink: average colour and coverage of each cell.
        var cells = [RGBA](repeating: .clear, count: w * h)
        var solid = [Bool](repeating: false, count: w * h)
        for ty in 0..<h {
            for tx in 0..<w {
                let x0 = bounds.x + Int(Double(tx) * scale), x1 = bounds.x + max(Int(Double(tx + 1) * scale), Int(Double(tx) * scale) + 1)
                let y0 = bounds.y + Int(Double(ty) * scale), y1 = bounds.y + max(Int(Double(ty + 1) * scale), Int(Double(ty) * scale) + 1)
                var r = 0.0, g = 0.0, b = 0.0, a = 0.0, n = 0.0
                for y in y0..<min(y1, image.height) {
                    for x in x0..<min(x1, image.width) {
                        let c = image[x, y]
                        let alpha = Double(c.a)
                        r += Double(c.r) * alpha
                        g += Double(c.g) * alpha
                        b += Double(c.b) * alpha
                        a += alpha
                        n += 1
                    }
                }
                guard n > 0, a > 0 else { continue }
                solid[ty * w + tx] = a / n >= 255 * 0.45
                cells[ty * w + tx] = RGBA(r: UInt8(r / a), g: UInt8(g / a), b: UInt8(b / a))
            }
        }
        solid = tidy(solid, w, h)
        guard solid.contains(true) else { return nil }

        // 2. Colours: k-means in Oklab, the biggest group is the fur.
        let indices = solid.indices.filter { solid[$0] }
        let groups = KMeans.cluster(indices.map { Oklab(cells[$0]) }, k: colorCount)
        let kawaii = groups.centers.map(\.kawaii)
        let fur = kawaii[0].rgba.rgb
        // Dark eyes, or golden ones on dark fur (they would not show).
        let eyeColor: UInt32 = kawaii[0].l < 0.55 ? 0xFFDB7A : 0x3A2A4C
        let outline = RigPalette.mix(RigPalette.mix(fur, 0x2E1F3A, 3, 4), 0x3A2A4C, 1, 4)
        // outline, fur, other colours, eye, shine, blush.
        let colors = [outline] + kawaii.map(\.rgba.rgb) + [eyeColor, 0xFFFFFF, 0xFF8FB1]
        var label = [UInt8](repeating: 0, count: w * h)
        for (i, cell) in indices.enumerated() { label[cell] = UInt8(groups.labels[i] + 2) }

        // 3. Into the frame, centred, standing on the bottom row but one.
        let frame = PixelPetRig.frameSize
        let ox = (frame.width - w) / 2, oy = frame.height - 2 - h
        var sprite = PixelSprite(width: frame.width, height: frame.height)
        for y in 0..<h {
            for x in 0..<w where label[y * w + x] != 0 { sprite[ox + x, oy + y] = label[y * w + x] }
        }
        // 4. Outline: every empty pixel next to the drawing.
        let body = sprite
        for y in 0..<frame.height {
            for x in 0..<frame.width where body[x, y] == 0 {
                if body[x - 1, y] > 1 || body[x + 1, y] > 1 || body[x, y - 1] > 1 || body[x, y + 1] > 1 {
                    sprite[x, y] = PixelPet.outline
                }
            }
        }

        // 5. Eyes and blush.
        let mapped = eyes.map { e in
            PixelPoint(x: ox + Int(((e.x - Double(bounds.x)) / scale).rounded(.down)),
                       y: oy + Int(((e.y - Double(bounds.y)) / scale).rounded(.down)))
        }
        let eyeWidth = w >= 14 ? 2 : 1
        let spots = eyeSpots(body, found: mapped, width: eyeWidth)
        var pet = PixelPet(species: species, colors: colors, sprite: sprite, eyes: spots, eyeWidth: eyeWidth)
        PixelPetRig.drawEyes(&sprite, pet, .open)
        drawBlush(&sprite, pet)
        drawMouth(&sprite, pet, dark: kawaii[0].l < 0.55)
        pet = PixelPet(species: species, colors: colors, sprite: sprite, eyes: spots, eyeWidth: eyeWidth)
        return pet
    }

    /// Removes lone pixels and spurs, fills pin holes, keeps the biggest piece.
    static func tidy(_ solid: [Bool], _ w: Int, _ h: Int) -> [Bool] {
        func at(_ s: [Bool], _ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < w && y < h && s[y * w + x] }
        func neighbours(_ s: [Bool], _ x: Int, _ y: Int) -> Int {
            [at(s, x - 1, y), at(s, x + 1, y), at(s, x, y - 1), at(s, x, y + 1)].filter { $0 }.count
        }
        var out = solid
        for y in 0..<h {
            for x in 0..<w {
                let n = neighbours(solid, x, y)
                if solid[y * w + x], n <= 1 { out[y * w + x] = false }
                if !solid[y * w + x], n >= 3 { out[y * w + x] = true }
            }
        }
        // Biggest 4-connected piece.
        var piece = [Int](repeating: -1, count: w * h)
        var sizes: [Int] = []
        for start in 0..<(w * h) where out[start] && piece[start] < 0 {
            let id = sizes.count
            var stack = [start]
            piece[start] = id
            var size = 0
            while let i = stack.popLast() {
                size += 1
                let x = i % w, y = i / w
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where at(out, nx, ny) {
                    let j = ny * w + nx
                    if piece[j] < 0 {
                        piece[j] = id
                        stack.append(j)
                    }
                }
            }
            sizes.append(size)
        }
        guard let biggest = sizes.indices.max(by: { sizes[$0] < sizes[$1] }) else { return out }
        return out.indices.map { out[$0] && piece[$0] == biggest }
    }

    /// Where the eyes go (top-left corners): Vision's, if they land on the
    /// drawing and look like a pair; else a third of the way down the head.
    static func eyeSpots(_ body: PixelSprite, found: [PixelPoint], width: Int) -> [PixelPoint] {
        let height = width > 1 ? 3 : 2
        func fits(_ p: PixelPoint) -> Bool {
            (0..<width).allSatisfy { dx in (0..<height).allSatisfy { dy in body[p.x + dx, p.y + dy] > 1 } }
        }
        if found.count == 2 {
            let pair = found.sorted { $0.x < $1.x }.map { PixelPoint(x: $0.x - width / 2, y: $0.y - 1) }
            if pair[1].x - pair[0].x >= width + 1, abs(pair[1].y - pair[0].y) <= 2, pair.allSatisfy(fits) {
                let y = (pair[0].y + pair[1].y) / 2
                return pair.map { PixelPoint(x: $0.x, y: y) }
            }
        }
        guard let box = body.opaqueBounds else { return [] }
        let row = box.y + max(2, Int((Double(min(box.height, box.width)) * 0.32).rounded()))
        var x0 = box.x + box.width, x1 = box.x - 1
        for x in box.x..<(box.x + box.width) where body[x, row] > 1 {
            x0 = min(x0, x)
            x1 = max(x1, x)
        }
        guard x1 >= x0 else { return [] }
        let center = Double(x0 + x1) / 2
        let gap = max(Double(width + 1), Double(x1 - x0 + 1) * 0.36)
        let left = Int((center - gap / 2 - Double(width) / 2).rounded())
        let right = Int((center + gap / 2 - Double(width) / 2).rounded())
        let spots = [PixelPoint(x: left, y: row), PixelPoint(x: right, y: row)]
        return spots.allSatisfy(fits) ? spots : [PixelPoint(x: Int(center) - width / 2, y: row)].filter(fits)
    }

    /// A tiny "v" smile between the eyes, a row under them: pink on dark fur.
    static func drawMouth(_ sprite: inout PixelSprite, _ pet: PixelPet, dark: Bool) {
        guard pet.eyes.count == 2 else { return }
        let cx = (pet.eyes[0].x + pet.eyes[1].x + pet.eyeWidth - 1) / 2
        let y = pet.eyes[0].y + pet.eyeHeight + 1
        let color = dark ? pet.blush : PixelPet.outline
        for (x, dy) in [(cx - 1, 0), (cx, 1), (cx + 1, 0)] where sprite[x, y + dy] > 1 && sprite[x, y + dy] < pet.eye {
            sprite[x, y + dy] = color
        }
    }

    /// Two pink pixels under each eye, on the outside, if they land on the fur.
    static func drawBlush(_ sprite: inout PixelSprite, _ pet: PixelPet) {
        guard pet.eyes.count == 2 else { return }
        let y = pet.eyes[0].y + pet.eyeHeight
        for (i, eye) in pet.eyes.enumerated() {
            let x = i == 0 ? eye.x - 1 : eye.x + pet.eyeWidth - 1
            for dx in 0..<2 where sprite[x + dx, y] > 1 && sprite[x + dx, y] < pet.eye {
                sprite[x + dx, y] = pet.blush
            }
        }
    }
}

extension RGBA {
    /// `0xRRGGBB`.
    var rgb: UInt32 { UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b) }
}
