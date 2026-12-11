import Foundation

/// Size of a pixel grid.
public struct PixelSize: Hashable, Codable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

/// A rectangle on a pixel grid.
public struct PixelRect: Hashable, Codable, Sendable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// 8-bit RGBA colour.
public struct RGBA: Hashable, Codable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8
    public var a: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    /// `0xRRGGBBAA`.
    public init(hex: UInt32) {
        r = UInt8((hex >> 24) & 0xFF)
        g = UInt8((hex >> 16) & 0xFF)
        b = UInt8((hex >> 8) & 0xFF)
        a = UInt8(hex & 0xFF)
    }

    public var hex: UInt32 {
        UInt32(r) << 24 | UInt32(g) << 16 | UInt32(b) << 8 | UInt32(a)
    }

    public static let clear = RGBA(r: 0, g: 0, b: 0, a: 0)
}

/// A palette-indexed image. Index 0 is always transparent.
public struct PixelSprite: Hashable, Sendable {
    public let width: Int
    public let height: Int
    /// Row-major palette indices, `width * height` values.
    public private(set) var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(width > 0 && height > 0, "empty sprite")
        precondition(pixels.count == width * height, "pixel count mismatch")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    public init(width: Int, height: Int) {
        self.init(width: width, height: height, pixels: Array(repeating: 0, count: width * height))
    }

    public subscript(x: Int, y: Int) -> UInt8 {
        get {
            guard x >= 0, y >= 0, x < width, y < height else { return 0 }
            return pixels[y * width + x]
        }
        set {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            pixels[y * width + x] = newValue
        }
    }

    /// Crops to `rect`; pixels outside the sprite are transparent.
    public func cropped(to rect: PixelRect) -> PixelSprite {
        var out = PixelSprite(width: max(1, rect.width), height: max(1, rect.height))
        for y in 0..<out.height {
            for x in 0..<out.width {
                out[x, y] = self[rect.x + x, rect.y + y]
            }
        }
        return out
    }

    /// Bounding box of the opaque pixels, or nil if fully transparent.
    public var opaqueBounds: PixelRect? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[y * width + x] != 0 {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return PixelRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Highest palette index used.
    public var maxIndex: UInt8 { pixels.max() ?? 0 }
}

extension Date {
    /// The date rounded down to a whole second (timer masks need whole-second phases).
    public var flooredToSecond: Date {
        Date(timeIntervalSinceReferenceDate: timeIntervalSinceReferenceDate.rounded(.down))
    }
}
