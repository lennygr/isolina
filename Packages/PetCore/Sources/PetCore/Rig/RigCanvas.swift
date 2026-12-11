import Foundation

/// A pixel of the rig's grid. Shapes keep pixels outside the frame: outlines
/// and shading must see them exactly as `Tools/art/rig.py` does.
public struct RigPoint: Hashable, Sendable {
    public var x: Int
    public var y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }
}

public typealias RigMask = Set<RigPoint>

/// Integer geometry in sub-pixel units (1/8 px), the same as the Python
/// prototype, so both draw exactly the same pixels. A pixel (x, y) is inside a
/// shape when its centre (8x+4, 8y+4) is.
enum RigShapes {
    static let su = 8

    /// Floor division, like Python's `//`.
    static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }

    /// Pixels whose centres may fall in [lo, hi] sub-units.
    static func span(_ lo: Int, _ hi: Int) -> ClosedRange<Int> {
        (floorDiv(lo, su) - 1)...(floorDiv(hi, su) + 1)
    }

    static func ellipse(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int) -> RigMask {
        var out = RigMask()
        let lim = rx * rx * ry * ry
        for y in span(cy - ry, cy + ry) {
            for x in span(cx - rx, cx + rx) {
                let dx = x * su + 4 - cx
                let dy = y * su + 4 - cy
                if dx * dx * ry * ry + dy * dy * rx * rx <= lim {
                    out.insert(RigPoint(x, y))
                }
            }
        }
        return out
    }

    /// Pixels with centres in [x0, x1) x [y0, y1).
    static func rect(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> RigMask {
        var out = RigMask()
        for y in span(y0, y1) {
            for x in span(x0, x1) {
                let px = x * su + 4, py = y * su + 4
                if x0 <= px, px < x1, y0 <= py, py < y1 {
                    out.insert(RigPoint(x, y))
                }
            }
        }
        return out
    }

    static func polygon(_ pts: [(Int, Int)]) -> RigMask {
        guard let minX = pts.map(\.0).min(), let maxX = pts.map(\.0).max(),
              let minY = pts.map(\.1).min(), let maxY = pts.map(\.1).max() else { return [] }
        var out = RigMask()
        for y in span(minY, maxY) {
            for x in span(minX, maxX) where inside(x * su + 4, y * su + 4, pts) {
                out.insert(RigPoint(x, y))
            }
        }
        return out
    }

    /// Even-odd rule with exact integer arithmetic.
    static func inside(_ px: Int, _ py: Int, _ pts: [(Int, Int)]) -> Bool {
        var result = false
        var j = pts.count - 1
        for i in 0..<pts.count {
            let (xi, yi) = pts[i]
            let (xj, yj) = pts[j]
            if (yi > py) != (yj > py) {
                let d = yj - yi
                let lhs = (px - xi) * d
                let rhs = (xj - xi) * (py - yi)
                if (d > 0 && lhs < rhs) || (d < 0 && lhs > rhs) {
                    result.toggle()
                }
            }
            j = i
        }
        return result
    }

    /// Pixels within `r` of a polyline.
    static func capsule(_ pts: [(Int, Int)], _ r: Int) -> RigMask {
        guard let minX = pts.map(\.0).min(), let maxX = pts.map(\.0).max(),
              let minY = pts.map(\.1).min(), let maxY = pts.map(\.1).max() else { return [] }
        var out = RigMask()
        for y in span(minY - r, maxY + r) {
            for x in span(minX - r, maxX + r) {
                let px = x * su + 4, py = y * su + 4
                for k in 0..<max(pts.count - 1, 0) {
                    let (ax, ay) = pts[k]
                    let (bx, by) = pts[k + 1]
                    if near(px, py, ax, ay, bx, by, r) {
                        out.insert(RigPoint(x, y))
                        break
                    }
                }
            }
        }
        return out
    }

    static func near(_ px: Int, _ py: Int, _ ax: Int, _ ay: Int, _ bx: Int, _ by: Int, _ r: Int) -> Bool {
        let abx = bx - ax, aby = by - ay
        let apx = px - ax, apy = py - ay
        let ab2 = abx * abx + aby * aby
        let dot = apx * abx + apy * aby
        if ab2 == 0 || dot <= 0 {
            return apx * apx + apy * apy <= r * r
        }
        if dot >= ab2 {
            let bpx = px - bx, bpy = py - by
            return bpx * bpx + bpy * bpy <= r * r
        }
        return (apx * apx + apy * apy) * ab2 - dot * dot <= r * r * ab2
    }

    /// Outer 1 px outline (4-neighbourhood).
    static func ring(_ mask: RigMask) -> RigMask {
        var out = RigMask()
        for p in mask {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let q = RigPoint(p.x + dx, p.y + dy)
                if !mask.contains(q) { out.insert(q) }
            }
        }
        return out
    }

    static func bottom(of mask: RigMask) -> Int {
        mask.map(\.y).max() ?? 0
    }

    static func top(of mask: RigMask) -> Int {
        mask.map(\.y).min() ?? 0
    }
}

/// The frame being drawn: palette indices, 0 = transparent.
struct RigCanvas {
    let w: Int
    let h: Int
    var px: [UInt8]

    init(w: Int = 32, h: Int = 32) {
        self.w = w
        self.h = h
        px = [UInt8](repeating: 0, count: w * h)
    }

    func get(_ x: Int, _ y: Int) -> UInt8 {
        guard x >= 0, y >= 0, x < w, y < h else { return 0 }
        return px[y * w + x]
    }

    mutating func set(_ x: Int, _ y: Int, _ c: UInt8) {
        guard x >= 0, y >= 0, x < w, y < h else { return }
        px[y * w + x] = c
    }

    mutating func paint(_ mask: RigMask, _ c: UInt8) {
        for p in mask { set(p.x, p.y, c) }
    }

    mutating func paint(_ mask: RigMask, _ c: UInt8, onlyOver: Set<UInt8>) {
        for p in mask where onlyOver.contains(get(p.x, p.y)) { set(p.x, p.y, c) }
    }

    /// Paints a small glyph; characters missing from the table are transparent.
    mutating func stamp(_ rows: [String], _ x0: Int, _ y0: Int) {
        for (dy, row) in rows.enumerated() {
            for (dx, ch) in row.enumerated() {
                if let c = RigPalette.glyphTable[ch] { set(x0 + dx, y0 + dy, c) }
            }
        }
    }

    /// A glyph with an outline of its own.
    mutating func stampOutlined(_ rows: [String], _ x0: Int, _ y0: Int) {
        var cells = RigMask()
        for (dy, row) in rows.enumerated() {
            for (dx, ch) in row.enumerated() where ch != "." {
                cells.insert(RigPoint(x0 + dx, y0 + dy))
            }
        }
        paint(RigShapes.ring(cells), RigPalette.out)
        stamp(rows, x0, y0)
    }

    /// A part with its own outer outline, on top of what is there.
    mutating func part(_ mask: RigMask, _ fill: UInt8, outline: UInt8 = RigPalette.out) {
        paint(RigShapes.ring(mask), outline)
        paint(mask, fill)
    }

    /// Shades the lowest pixel of every column of a mask.
    mutating func shadeBottom(_ mask: RigMask, fill: UInt8, shade: UInt8) {
        var bottoms: [Int: Int] = [:]
        for p in mask { bottoms[p.x] = max(bottoms[p.x] ?? p.y, p.y) }
        for (x, y) in bottoms where get(x, y) == fill { set(x, y, shade) }
    }

    var sprite: PixelSprite { PixelSprite(width: w, height: h, pixels: px) }
}
