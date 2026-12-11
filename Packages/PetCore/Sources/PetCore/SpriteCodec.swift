import Foundation

/// Compact sprite pack that travels inside the Live Activity attributes when
/// the App Group is not available (channel "b"). Palette-indexed (max 16
/// colours, 4 bit), run-length encoded, each frame stored either as a key frame
/// or as a XOR delta against the previous one, then base64 encoded.
///
/// Live Activity data (static + dynamic) must stay under 4 KB: see
/// `SpriteCodec.maxEncodedBytes` and the unit tests.
public struct EncodedSpritePack: Codable, Hashable, Sendable {
    /// Format version.
    public var v: Int
    public var w: Int
    public var h: Int
    /// Palette, base64 of RGBA bytes.
    public var p: String
    /// Frames, base64 of the RLE stream.
    public var f: String
    /// Clip name -> one base-36 digit per step (index of the unique frame).
    public var c: [String: String]
    /// Clip name -> face rectangle [x, y, w, h].
    public var r: [String: [Int]]

    public init(v: Int, w: Int, h: Int, p: String, f: String, c: [String: String], r: [String: [Int]]) {
        self.v = v
        self.w = w
        self.h = h
        self.p = p
        self.f = f
        self.c = c
        self.r = r
    }
}

public enum SpriteCodecError: Error, Equatable, Sendable {
    case unsupportedVersion(Int)
    case invalidSize
    case tooManyColors
    case tooManyFrames
    case invalidBase64
    case truncated
    case badClip(String)
}

public enum SpriteCodec {
    public static let version = 1
    public static let maxSide = 64
    public static let maxColors = 16
    /// Budget for the sprite pack inside the 4 KB Live Activity payload.
    public static let maxEncodedBytes = 3_000
    private static let digits = Array("0123456789abcdefghijklmnopqrstuvwxyz")

    // MARK: encode

    /// Encodes `kinds` of an artwork (default: all its clips).
    public static func encode(_ art: PetArtwork, kinds: [PetAnimationKind]? = nil) throws -> EncodedSpritePack {
        let w = art.frameSize.width, h = art.frameSize.height
        guard (1...maxSide).contains(w), (1...maxSide).contains(h) else { throw SpriteCodecError.invalidSize }
        guard art.palette.count <= maxColors else { throw SpriteCodecError.tooManyColors }
        var unique: [PixelSprite] = []
        var clips: [String: String] = [:]
        var faces: [String: [Int]] = [:]
        let wanted = kinds ?? PetAnimationKind.allCases.filter { art.clips[$0] != nil }
        for kind in wanted {
            guard let clip = art.clips[kind] else { continue }
            var steps = ""
            for frame in clip.frames {
                guard frame.width == w, frame.height == h, frame.maxIndex < art.palette.count || art.palette.isEmpty
                else { throw SpriteCodecError.invalidSize }
                let index: Int
                if let i = unique.firstIndex(of: frame) {
                    index = i
                } else {
                    unique.append(frame)
                    index = unique.count - 1
                }
                guard index < digits.count else { throw SpriteCodecError.tooManyFrames }
                steps.append(digits[index])
            }
            clips[kind.rawValue] = steps
            faces[kind.rawValue] = [clip.face.x, clip.face.y, clip.face.width, clip.face.height]
        }
        var stream: [UInt8] = []
        var previous: [UInt8]?
        for frame in unique {
            let key = rle(frame.pixels)
            if let prev = previous {
                let delta = rle(zip(frame.pixels, prev).map { $0 ^ $1 })
                if delta.count < key.count {
                    stream.append(1)
                    stream.append(contentsOf: delta)
                } else {
                    stream.append(0)
                    stream.append(contentsOf: key)
                }
            } else {
                stream.append(0)
                stream.append(contentsOf: key)
            }
            previous = frame.pixels
        }
        var paletteBytes: [UInt8] = []
        for c in art.palette { paletteBytes += [c.r, c.g, c.b, c.a] }
        return EncodedSpritePack(v: version, w: w, h: h,
                                 p: Data(paletteBytes).base64EncodedString(),
                                 f: Data(stream).base64EncodedString(),
                                 c: clips, r: faces)
    }

    /// Run-length encoding of 4-bit values: high nibble = value, low nibble =
    /// length-1 (1...15); low nibble 15 means "16 + next byte" (16...271).
    static func rle(_ values: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        var i = 0
        while i < values.count {
            let v = values[i] & 0x0F
            var run = 1
            while i + run < values.count, values[i + run] & 0x0F == v, run < 271 { run += 1 }
            if run <= 15 {
                out.append(v << 4 | UInt8(run - 1))
            } else {
                out.append(v << 4 | 0x0F)
                out.append(UInt8(run - 16))
            }
            i += run
        }
        return out
    }

    // MARK: decode

    public static func decode(_ pack: EncodedSpritePack) throws -> PetArtwork {
        guard pack.v == version else { throw SpriteCodecError.unsupportedVersion(pack.v) }
        guard (1...maxSide).contains(pack.w), (1...maxSide).contains(pack.h) else { throw SpriteCodecError.invalidSize }
        guard let pal = Data(base64Encoded: pack.p), let raw = Data(base64Encoded: pack.f) else {
            throw SpriteCodecError.invalidBase64
        }
        guard pal.count % 4 == 0, pal.count / 4 <= maxColors else { throw SpriteCodecError.tooManyColors }
        let palBytes = [UInt8](pal)
        let palette = stride(from: 0, to: palBytes.count, by: 4).map {
            RGBA(r: palBytes[$0], g: palBytes[$0 + 1], b: palBytes[$0 + 2], a: palBytes[$0 + 3])
        }
        let bytes = [UInt8](raw)
        let count = pack.w * pack.h
        var frames: [PixelSprite] = []
        var pos = 0
        var previous: [UInt8]?
        while pos < bytes.count {
            guard frames.count < digits.count else { throw SpriteCodecError.tooManyFrames }
            let mode = bytes[pos]
            pos += 1
            var px: [UInt8] = []
            px.reserveCapacity(count)
            while px.count < count {
                guard pos < bytes.count else { throw SpriteCodecError.truncated }
                let t = bytes[pos]
                pos += 1
                var run = Int(t & 0x0F) + 1
                if t & 0x0F == 0x0F {
                    guard pos < bytes.count else { throw SpriteCodecError.truncated }
                    run = 16 + Int(bytes[pos])
                    pos += 1
                }
                guard px.count + run <= count else { throw SpriteCodecError.truncated }
                px.append(contentsOf: repeatElement(t >> 4, count: run))
            }
            if mode == 1 {
                guard let prev = previous else { throw SpriteCodecError.truncated }
                px = zip(px, prev).map { $0 ^ $1 }
            }
            if !palette.isEmpty, let m = px.max(), Int(m) >= palette.count { throw SpriteCodecError.tooManyColors }
            frames.append(PixelSprite(width: pack.w, height: pack.h, pixels: px))
            previous = px
        }
        var clips: [PetAnimationKind: PetAnimationClip] = [:]
        for (name, steps) in pack.c {
            guard let kind = PetAnimationKind(rawValue: name) else { continue }
            var clipFrames: [PixelSprite] = []
            for ch in steps {
                guard let i = digits.firstIndex(of: ch), i < frames.count else { throw SpriteCodecError.badClip(name) }
                clipFrames.append(frames[i])
            }
            guard !clipFrames.isEmpty else { throw SpriteCodecError.badClip(name) }
            let r = pack.r[name] ?? [0, 0, pack.w, pack.h]
            let face = r.count == 4
                ? PixelRect(x: r[0], y: r[1], width: max(1, min(r[2], pack.w)), height: max(1, min(r[3], pack.h)))
                : PixelRect(x: 0, y: 0, width: pack.w, height: pack.h)
            clips[kind] = PetAnimationClip(kind: kind, frames: clipFrames, face: face)
        }
        return PetArtwork(palette: palette, frameSize: PixelSize(width: pack.w, height: pack.h), clips: clips)
    }

    /// Size of the pack once JSON encoded.
    public static func jsonSize(_ pack: EncodedSpritePack) -> Int {
        (try? JSONEncoder().encode(pack).count) ?? .max
    }

    /// Encodes as many clips as fit in `budget` bytes of JSON, most important first.
    public static func encodeFitting(_ art: PetArtwork, budget: Int = maxEncodedBytes) throws -> EncodedSpritePack {
        let priority: [PetAnimationKind] = [.idle, .sleep, .love, .happy, .blink, .eat, .tired,
                                            .run, .dance, .wave, .stretch]
        var kinds = priority.filter { art.clips[$0] != nil }
        while true {
            let pack = try encode(art, kinds: kinds)
            if jsonSize(pack) <= budget || kinds.count <= 1 { return pack }
            kinds.removeLast()
        }
    }
}
