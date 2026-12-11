import CoreGraphics
import Foundation
import Testing
import PetCore
@testable import PetCoreUI

@Suite("Sprite images")
struct SpriteImageTests {
    @Test func palettePixelsBecomePremultipliedRGBA() throws {
        let palette = [RGBA.clear, RGBA(r: 255, g: 0, b: 0), RGBA(r: 0, g: 0, b: 255, a: 128)]
        let sprite = PixelSprite(width: 3, height: 1, pixels: [1, 0, 2])
        let image = try #require(SpriteImage.cgImage(sprite, palette: palette))
        #expect(image.width == 3 && image.height == 1)
        let bytes = try #require(image.dataProvider?.data as Data?)
        #expect(Array(bytes.prefix(12)) == [255, 0, 0, 255, 0, 0, 0, 0, 0, 0, 128, 128])
    }

    @Test func identicalFramesShareOneImage() {
        let palette = [RGBA.clear, RGBA(r: 1, g: 2, b: 3)]
        let a = PixelSprite(width: 2, height: 2, pixels: [1, 0, 0, 1])
        let b = PixelSprite(width: 2, height: 2, pixels: [0, 1, 1, 0])
        let images = SpriteImage.cgImages([a, b, a], palette: palette)
        #expect(images.count == 3)
        #expect(images[0] === images[2])
        #expect(images[0] !== images[1])
    }
}
