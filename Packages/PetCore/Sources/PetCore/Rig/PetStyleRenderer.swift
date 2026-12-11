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
        func at(_ x: Int, _ y: Int) -> UInt8 {
            px[min(max(y, 0), h - 1) * w + min(max(x, 0), w - 1)]
        }
        for y in 0..<h {
            for x in 0..<w {
                let p = px[y * w + x]
                let a = at(x, y - 1), b = at(x + 1, y), c = at(x - 1, y), d = at(x, y + 1)
                let o = 2 * y * ow + 2 * x
                out[o] = c == a && c != d && a != b ? a : p
                out[o + 1] = a == b && a != c && b != d ? b : p
                out[o + ow] = d == c && d != b && c != a ? c : p
                out[o + ow + 1] = b == d && b != a && d != c ? d : p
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
        let flat: Set<Int> = [roles.outline, roles.eye, roles.shine]
        let w: Int, h: Int, idx: [UInt8]
        if style == .pixelKawaii {
            (w, h, idx) = (sprite.width, sprite.height, sprite.pixels)
        } else {
            idx = scale2x(scale2x(sprite.pixels, sprite.width, sprite.height), 2 * sprite.width, 2 * sprite.height)
            (w, h) = (4 * sprite.width, 4 * sprite.height)
        }
        let margin = Self.margin(style)
        let ow = w + 2 * margin, oh = h + 2 * margin
        var rgba = [UInt8](repeating: 0, count: ow * oh * 4)
        func put(_ x: Int, _ y: Int, _ v: UInt32, _ a: UInt8) {
            let o = (y * ow + x) * 4
            rgba[o] = UInt8((v >> 16) & 0xFF)
            rgba[o + 1] = UInt8((v >> 8) & 0xFF)
            rgba[o + 2] = UInt8(v & 0xFF)
            rgba[o + 3] = a
        }
        func index(_ x: Int, _ y: Int) -> Int {
            x >= 0 && x < w && y >= 0 && y < h ? Int(idx[y * w + x]) : 0
        }
        if style == .claySticker {
            // Shadow, then the white die-cut border: the silhouette grown by 4 px.
            var grown = [Bool](repeating: false, count: ow * oh)
            for y in 0..<h {
                for x in 0..<w where idx[y * w + x] != 0 {
                    for dy in -4...4 {
                        for dx in -4...4 where dx * dx + dy * dy <= 18 {
                            let gx = x + margin + dx, gy = y + margin + dy
                            if gx >= 0, gx < ow, gy >= 0, gy < oh { grown[gy * ow + gx] = true }
                        }
                    }
                }
            }
            for y in 0..<oh {
                for x in 0..<ow {
                    let sx = x - 3, sy = y - 4
                    if sx >= 0, sx < ow, sy >= 0, sy < oh, grown[sy * ow + sx], !grown[y * ow + x] {
                        put(x, y, 0x2E1F3A, 70)
                    }
                }
            }
            for y in 0..<oh {
                for x in 0..<ow where grown[y * ow + x] {
                    put(x, y, 0xFFFFFF, 255)
                }
            }
        }
        for y in 0..<h {
            for x in 0..<w {
                let i = Int(idx[y * w + x])
                guard i != 0, i < pal.count, pal[i].a != 0 else { continue }
                var v = pal[i].hex >> 8
                if style == .claySticker && !flat.contains(i) {
                    // Clay: light from the top left, a darker lower right rim.
                    let up = index(x - 2, y - 2), down = index(x + 2, y + 2)
                    if up == 0 || up == roles.outline {
                        v = RigPalette.mix(v, 0xFFFFFF, 2, 5)
                    } else if down == 0 || down == roles.outline {
                        v = RigPalette.mix(v, 0x2E1F3A, 1, 6)
                    }
                }
                put(x + margin, y + margin, v, pal[i].a)
            }
        }
        return StyledFrame(width: ow, height: oh, rgba: rgba)
    }
}
