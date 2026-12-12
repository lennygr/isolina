import Foundation
import Testing
@testable import PetCore

@Suite("SpriteCodec")
struct SpriteCodecTests {
    /// Packs carry the 1 fps clips (as the app sends them).
    let art = BuiltInPets.artwork(id: "nuvola", fast: false)!

    @Test func roundTripKeepsEveryFrame() throws {
        let pack = try SpriteCodec.encode(art)
        let decoded = try SpriteCodec.decode(pack)
        #expect(decoded.palette == art.palette)
        #expect(decoded.frameSize == art.frameSize)
        for kind in art.availableAnimations {
            #expect(decoded.clip(kind).frames == art.clip(kind).frames, "clip \(kind.rawValue)")
            #expect(decoded.clip(kind).face == art.clip(kind).face)
        }
    }

    @Test func fittingPackStaysUnderBudget() throws {
        let pack = try SpriteCodec.encodeFitting(art)
        let size = SpriteCodec.jsonSize(pack)
        #expect(size <= SpriteCodec.maxEncodedBytes, "sprite pack is \(size) bytes")
        let decoded = try SpriteCodec.decode(pack)
        #expect(decoded.clips[.idle] != nil, "idle must always fit")
    }

    @Test func rleRoundTripsLongRuns() throws {
        let w = 64, h = 64
        var pixels = [UInt8](repeating: 0, count: w * h)
        for i in 0..<pixels.count where i % 97 == 0 { pixels[i] = UInt8(i % 15 + 1) }
        let sprite = PixelSprite(width: w, height: h, pixels: pixels)
        let palette = (0..<16).map { RGBA(r: UInt8($0 * 16), g: 0, b: 0) }
        let clip = PetAnimationClip(kind: .idle, frames: [sprite, sprite, PixelSprite(width: w, height: h)],
                                    face: PixelRect(x: 0, y: 0, width: w, height: h))
        let artwork = PetArtwork(palette: palette, frameSize: PixelSize(width: w, height: h), clips: [.idle: clip])
        let decoded = try SpriteCodec.decode(SpriteCodec.encode(artwork))
        #expect(decoded.clip(.idle).frames == clip.frames)
    }

    @Test func rejectsCorruptData() throws {
        var pack = try SpriteCodec.encode(art, kinds: [.idle])
        pack.f = String(pack.f.dropLast(8))
        #expect(throws: SpriteCodecError.self) { try SpriteCodec.decode(pack) }
        var bad = try SpriteCodec.encode(art, kinds: [.idle])
        bad.v = 99
        #expect(throws: SpriteCodecError.unsupportedVersion(99)) { try SpriteCodec.decode(bad) }
        var clip = try SpriteCodec.encode(art, kinds: [.idle])
        clip.c["idle"] = "zz"
        #expect(throws: SpriteCodecError.badClip("idle")) { try SpriteCodec.decode(clip) }
    }

    @Test func rejectsTooManyColors() {
        let palette = (0..<17).map { RGBA(r: UInt8($0), g: 0, b: 0) }
        let clip = PetAnimationClip(kind: .idle, frames: [PixelSprite(width: 4, height: 4)],
                                    face: PixelRect(x: 0, y: 0, width: 4, height: 4))
        let artwork = PetArtwork(palette: palette, frameSize: PixelSize(width: 4, height: 4), clips: [.idle: clip])
        #expect(throws: SpriteCodecError.tooManyColors) { try SpriteCodec.encode(artwork) }
    }
}
