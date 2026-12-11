import Foundation

/// Which palette index plays which role in the render styles.
public struct StyleRoles: Hashable, Sendable {
    public var outline: Int
    public var fur: Int
    public var eye: Int
    public var shine: Int

    public init(outline: Int, fur: Int, eye: Int, shine: Int) {
        self.outline = outline
        self.fur = fur
        self.eye = eye
        self.shine = shine
    }

    /// Rig pets (`RigPalette`).
    public static let rig = StyleRoles(outline: 1, fur: 2, eye: 8, shine: 9)
    /// Nuvola's palette.
    public static let nuvola = StyleRoles(outline: 1, fur: 2, eye: 7, shine: 8)
}

/// A frame drawn in a render style: RGBA bytes, straight (not premultiplied) alpha.
public struct StyledFrame: Hashable, Sendable {
    public let width: Int
    public let height: Int
    public let rgba: [UInt8]

    /// The pixels inside `rect` (output pixels, inside the frame).
    public func cropped(to rect: PixelRect) -> StyledFrame {
        var out = [UInt8]()
        out.reserveCapacity(rect.width * rect.height * 4)
        for y in rect.y..<(rect.y + rect.height) {
            let start = (y * width + rect.x) * 4
            out.append(contentsOf: rgba[start..<(start + rect.width * 4)])
        }
        return StyledFrame(width: rect.width, height: rect.height, rgba: out)
    }
}

/// The three render styles are modes of the renderer, not separate art: they
/// work on any palette-indexed frame (rig pets, Nuvola, photo pets).
/// A port of `render_style()` in `Tools/art/rig.py`, byte for byte.
public enum PetStyleRenderer {
    /// Output pixels per frame pixel.
    public static func scale(_ style: PetRenderStyle) -> Int { style == .pixelKawaii ? 1 : 4 }

    /// Output pixels added on every side (the sticker border).
    public static func margin(_ style: PetRenderStyle) -> Int { style == .claySticker ? 4 : 0 }

    /// EPX / Scale2x on palette indices: rounds the diagonal staircases.
    public static func scale2x(_ px: [UInt8], _ w: Int, _ h: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 4 * w * h)
        let ow = 2 * w
        px.withUnsafeBufferPointer { px in
            out.withUnsafeMutableBufferPointer { out in
                for y in 0..<h {
                    // Rows above and below, clamped at the edges.
                    let up = max(y - 1, 0) * w, row = y * w, down = min(y + 1, h - 1) * w
                    for x in 0..<w {
                        let p = px[row + x]
                        let a = px[up + x], d = px[down + x]
                        let b = px[row + min(x + 1, w - 1)], c = px[row + max(x - 1, 0)]
                        let o = 2 * y * ow + 2 * x
                        out[o] = c == a && c != d && a != b ? a : p
                        out[o + 1] = a == b && a != c && b != d ? b : p
                        out[o + ow] = d == c && d != b && c != a ? c : p
                        out[o + ow + 1] = b == d && b != a && d != c ? d : p
                    }
                }
            }
        }
        return out
    }

    /// The palette as `style` draws it: pastel lightens everything but the eye shine.
    public static func palette(_ palette: [RGBA], style: PetRenderStyle, roles: StyleRoles) -> [RGBA] {
        guard style == .softPastel else { return palette }
        let fur = roles.fur < palette.count ? palette[roles.fur].hex >> 8 : 0xFFFFFF
        return palette.enumerated().map { i, c in
            if i == 0 || c.a == 0 { return c }
            var v = c.hex >> 8
            if i == roles.outline {
                v = RigPalette.mix(RigPalette.mix(v, fur, 2, 5), 0xFFFFFF, 1, 6)
            } else if i == roles.eye {
                v = RigPalette.mix(v, 0x8A7A9A, 1, 4)
            } else if i != roles.shine {
                v = RigPalette.mix(v, 0xFFFFFF, 1, 3)
            }
            return RGBA(hex: v << 8 | UInt32(c.a))
        }
    }

    /// `sprite` drawn in `style`: `scale(style)` times larger, plus `margin(style)` on every side.
    public static func render(_ sprite: PixelSprite, palette: [RGBA], style: PetRenderStyle,
                              roles: StyleRoles) -> StyledFrame {
        let pal = Self.palette(palette, style: style, roles: roles)
        let w: Int, h: Int, idx: [UInt8]
        if style == .pixelKawaii {
            (w, h, idx) = (sprite.width, sprite.height, sprite.pixels)
        } else {
            idx = scale2x(scale2x(sprite.pixels, sprite.width, sprite.height), 2 * sprite.width, 2 * sprite.height)
            (w, h) = (4 * sprite.width, 4 * sprite.height)
        }
        let margin = Self.margin(style)
        let ow = w + 2 * margin, oh = h + 2 * margin
        let clay = style == .claySticker
        // Palette as 0xRRGGBB plus alpha, read without bounds or hashing in the loops.
        let colors = pal.map { $0.hex >> 8 }
        let alphas = pal.map { $0.a }
        // Clay shading per palette entry: lit (top left) and rim (lower right).
        let lit = colors.map { RigPalette.mix($0, 0xFFFFFF, 2, 5) }
        let rim = colors.map { RigPalette.mix($0, 0x2E1F3A, 1, 6) }
        let shaded = (0..<colors.count).map { clay && $0 != roles.outline && $0 != roles.eye && $0 != roles.shine }
        var rgba = [UInt8](repeating: 0, count: ow * oh * 4)
        let words = (ow + 63) / 64
        let grown = clay ? Self.grown(idx, w, h, margin: margin) : []
        let outline = roles.outline
        idx.withUnsafeBufferPointer { idx in
            grown.withUnsafeBufferPointer { grown in
            rgba.withUnsafeMutableBufferPointer { out in
                func put(_ o: Int, _ v: UInt32, _ a: UInt8) {
                    out[o] = UInt8((v >> 16) & 0xFF)
                    out[o + 1] = UInt8((v >> 8) & 0xFF)
                    out[o + 2] = UInt8(v & 0xFF)
                    out[o + 3] = a
                }
                if clay {
                    // The white die-cut border (the silhouette grown by 4 px) and,
                    // where there is no border, its shadow 3 px right and 4 px down.
                    func isGrown(_ x: Int, _ y: Int) -> Bool { grown[y * words + x >> 6] >> UInt64(x & 63) & 1 != 0 }
                    for y in 0..<oh {
                        for x in 0..<ow {
                            if isGrown(x, y) {
                                put((y * ow + x) * 4, 0xFFFFFF, 255)
                            } else if x >= 3, y >= 4, isGrown(x - 3, y - 4) {
                                put((y * ow + x) * 4, 0x2E1F3A, 70)
                            }
                        }
                    }
                }
                for y in 0..<h {
                    for x in 0..<w {
                        let i = Int(idx[y * w + x])
                        guard i != 0, i < colors.count, alphas[i] != 0 else { continue }
                        var v = colors[i]
                        if shaded[i] {
                            // Clay: light from the top left, a darker lower right rim.
                            let up = x >= 2 && y >= 2 ? Int(idx[(y - 2) * w + x - 2]) : 0
                            let down = x + 2 < w && y + 2 < h ? Int(idx[(y + 2) * w + x + 2]) : 0
                            if up == 0 || up == outline {
                                v = lit[i]
                            } else if down == 0 || down == outline {
                                v = rim[i]
                            }
                        }
                        put(((y + margin) * ow + x + margin) * 4, v, alphas[i])
                    }
                }
            }
            }
        }
        return StyledFrame(width: ow, height: oh, rgba: rgba)
    }

    /// The opaque pixels grown by the disc `dx² + dy² <= 18`, as bit rows in
    /// output coordinates (`(ow + 63) / 64` words a row, bit `x & 63` of word
    /// `x >> 6`; `margin` must be at least 4). The disc is a stack of rows (half
    /// widths 1 3 3 4 4 4 3 3 1 by dy), so each source row is widened once per
    /// half width and the rows are OR-ed: the same pixels as stamping the disc
    /// on every opaque pixel, in far fewer steps.
    static func grown(_ idx: [UInt8], _ w: Int, _ h: Int, margin: Int) -> [UInt64] {
        let ow = w + 2 * margin, oh = h + 2 * margin
        let words = (ow + 63) / 64
        // widened[(k * h + sy) * words + j]: row sy widened by half width 1, 3, 4 (k = 0, 1, 2).
        var widened = [UInt64](repeating: 0, count: 3 * h * words)
        var grown = [UInt64](repeating: 0, count: oh * words)
        idx.withUnsafeBufferPointer { idx in
            widened.withUnsafeMutableBufferPointer { widened in
                var row = [UInt64](repeating: 0, count: words)
                for sy in 0..<h {
                    for j in 0..<words { row[j] = 0 }
                    for x in 0..<w where idx[sy * w + x] != 0 {
                        let gx = x + margin
                        row[gx >> 6] |= 1 << UInt64(gx & 63)
                    }
                    var acc = row
                    for d in 1...4 {
                        // Shift by d columns both ways (bits move across words).
                        for j in 0..<words {
                            let up = row[j] << UInt64(d) | (j > 0 ? row[j - 1] >> UInt64(64 - d) : 0)
                            let down = row[j] >> UInt64(d) | (j + 1 < words ? row[j + 1] << UInt64(64 - d) : 0)
                            acc[j] |= up | down
                        }
                        let k = d == 1 ? 0 : d == 3 ? 1 : d == 4 ? 2 : -1
                        if k >= 0 {
                            for j in 0..<words { widened[(k * h + sy) * words + j] = acc[j] }
                        }
                    }
                }
                grown.withUnsafeMutableBufferPointer { grown in
                    for gy in 0..<oh {
                        for dy in -4...4 {
                            let sy = gy - margin - dy
                            guard sy >= 0, sy < h else { continue }
                            let k = abs(dy) == 4 ? 0 : abs(dy) >= 2 ? 1 : 2
                            for j in 0..<words { grown[gy * words + j] |= widened[(k * h + sy) * words + j] }
                        }
                    }
                }
            }
        }
        return grown
    }
}
