import Foundation

/// A pet pixelated from a photo: its drawing at rest and where its eyes are.
/// That is all that travels to the Live Activity (a few hundred bytes, see
/// `IsolinaTests`): the animations are made from it on the spot
/// (`PixelPetRig`), like a rig pet's from its recipe.
public struct PixelPet: Codable, Hashable, Sendable {
    public var species: PetSpecies
    /// Colours of the indices 1...n (0 is transparent), `0xRRGGBB`:
    /// outline, fur, the other photo colours, then eye, shine and blush.
    public var colors: [UInt32]
    /// The drawing at rest (`PixelPetRig.frameSize`): a format byte, then the
    /// indices run-length encoded (0) or two per byte (1), whichever is
    /// shorter, so it never takes more than 513 bytes.
    public var data: Data
    /// Top-left corner of each eye, and the eyes' width: 2 (3 tall) or 1 (2 tall).
    public var eyes: [PixelPoint]
    public var eyeWidth: Int
    public var eyeHeight: Int { eyeWidth > 1 ? 3 : 2 }

    /// Real poses from more photos ("Improve the poses"): "run" (from the
    /// side) and "sleep" (lying down), in the same format as `data`. Without
    /// them `PixelPetRig` makes every pose from the drawing at rest.
    public var poses: [String: Data]? = nil
    /// Worn things added in "Touch up" (bow, cap, crown, heart glasses,
    /// scarf), drawn by `PixelPetRig` in its effect colours.
    public var accessories: [PetAccessory]? = nil

    public init(species: PetSpecies, colors: [UInt32], sprite: PixelSprite, eyes: [PixelPoint], eyeWidth: Int) {
        self.species = species
        self.colors = colors
        data = Self.encode(sprite)
        self.eyes = eyes
        self.eyeWidth = eyeWidth
    }

    enum CodingKeys: String, CodingKey {
        case species = "s", colors = "c", data = "d", eyes = "e", eyeWidth = "w", poses = "p", accessories = "a"
    }

    /// Run-length encoded (0) or two indices per byte (1), whichever is shorter.
    static func encode(_ sprite: PixelSprite) -> Data {
        let pixels = sprite.pixels
        let rle = SpriteCodec.rle(pixels)
        var packed: [UInt8] = []
        for i in stride(from: 0, to: pixels.count, by: 2) {
            let low: UInt8 = i + 1 < pixels.count ? pixels[i + 1] & 0x0F : 0
            packed.append(pixels[i] << 4 | low)
        }
        return rle.count <= packed.count ? Data([0] + rle) : Data([1] + packed)
    }

    /// A real pose ("run", "sleep"), if one was added.
    public func pose(_ name: String) -> PixelSprite? {
        poses?[name].flatMap { decode($0) }
    }

    public mutating func setPose(_ name: String, _ sprite: PixelSprite?) {
        var all = poses ?? [:]
        all[name] = sprite.map(Self.encode)
        poses = all.isEmpty ? nil : all
    }

    /// Palette indices of the roles.
    public static let outline: UInt8 = 1
    public static let fur: UInt8 = 2
    public var eye: UInt8 { UInt8(colors.count - 2) }
    public var shine: UInt8 { UInt8(colors.count - 1) }
    public var blush: UInt8 { UInt8(colors.count) }
    /// Light eyes (on dark fur) get a dark pupil.
    public var lightEyes: Bool {
        guard colors.count >= 2 else { return false }
        let c = colors[colors.count - 3]
        let luma = 0.299 * Double(c >> 16 & 0xFF) + 0.587 * Double(c >> 8 & 0xFF) + 0.114 * Double(c & 0xFF)
        return luma > 128
    }

    /// The drawing at rest, or nil if the data is damaged.
    public var sprite: PixelSprite? { decode(data) }

    func decode(_ data: Data) -> PixelSprite? {
        let size = PixelPetRig.frameSize
        let count = size.width * size.height
        let bytes = [UInt8](data.dropFirst())
        let pixels: [UInt8]?
        switch data.first {
        case 0: pixels = SpriteCodec.unrle(bytes, count: count)
        case 1 where bytes.count == (count + 1) / 2:
            var out: [UInt8] = []
            out.reserveCapacity(count + 1)
            for b in bytes {
                out.append(b >> 4)
                out.append(b & 0x0F)
            }
            pixels = Array(out.prefix(count))
        default: pixels = nil
        }
        guard let pixels, let top = pixels.max(), Int(top) <= colors.count else { return nil }
        return PixelSprite(width: size.width, height: size.height, pixels: pixels)
    }
}

/// A point on a pixel grid.
public struct PixelPoint: Codable, Hashable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    // Compact: [x, y].
    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        x = try c.decode(Int.self)
        y = try c.decode(Int.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(x)
        try c.encode(y)
    }
}

extension SpriteCodec {
    /// Decodes `rle(_:)`: nil unless it gives exactly `count` values.
    static func unrle(_ bytes: [UInt8], count: Int) -> [UInt8]? {
        var out: [UInt8] = []
        out.reserveCapacity(count)
        var pos = 0
        while pos < bytes.count {
            let t = bytes[pos]
            pos += 1
            var run = Int(t & 0x0F) + 1
            if t & 0x0F == 0x0F {
                guard pos < bytes.count else { return nil }
                run = 16 + Int(bytes[pos])
                pos += 1
            }
            guard out.count + run <= count else { return nil }
            out.append(contentsOf: repeatElement(t >> 4, count: run))
        }
        return out.count == count ? out : nil
    }
}
