import CoreGraphics
import Foundation
import PetCore
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Turns palette-indexed sprites into CGImages (RGBA8, premultiplied).
public enum SpriteImage {
    public static func cgImage(_ sprite: PixelSprite, palette: [RGBA]) -> CGImage? {
        let w = sprite.width, h = sprite.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            let idx = Int(sprite.pixels[i])
            guard idx != 0, idx < palette.count else { continue }
            let c = palette[idx]
            let a = UInt16(c.a)
            bytes[i * 4] = UInt8(UInt16(c.r) * a / 255)
            bytes[i * 4 + 1] = UInt8(UInt16(c.g) * a / 255)
            bytes[i * 4 + 2] = UInt8(UInt16(c.b) * a / 255)
            bytes[i * 4 + 3] = c.a
        }
        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    public static func cgImages(_ sprites: [PixelSprite], palette: [RGBA]) -> [CGImage] {
        // Reuse the image of identical frames (clips repeat poses).
        var cache: [PixelSprite: CGImage] = [:]
        return sprites.compactMap { sprite in
            if let hit = cache[sprite] { return hit }
            let img = cgImage(sprite, palette: palette)
            cache[sprite] = img
            return img
        }
    }

    /// A frame of a render style. Unlike pixel sprites it is drawn smoothed
    /// (`shouldInterpolate`, honoured by `PixelImageView`).
    public static func cgImage(_ frame: StyledFrame) -> CGImage? {
        var bytes = frame.rgba
        bytes.withUnsafeMutableBufferPointer { bytes in
            var i = 0
            while i < bytes.count {
                let a = UInt16(bytes[i + 3])
                if a < 255 {
                    bytes[i] = UInt8(UInt16(bytes[i]) * a / 255)
                    bytes[i + 1] = UInt8(UInt16(bytes[i + 1]) * a / 255)
                    bytes[i + 2] = UInt8(UInt16(bytes[i + 2]) * a / 255)
                }
                i += 4
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: frame.width, height: frame.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: frame.width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// `sprites` drawn in `style`; `roles` says which palette indices are outline, fur, eyes, shine.
    public static func cgImages(_ sprites: [PixelSprite], palette: [RGBA], style: PetRenderStyle,
                                roles: StyleRoles) -> [CGImage] {
        guard style != .pixelKawaii else { return cgImages(sprites, palette: palette) }
        var cache: [PixelSprite: CGImage] = [:]
        return sprites.compactMap { sprite in
            if let hit = cache[sprite] { return hit }
            let img = cgImage(PetStyleRenderer.render(sprite, palette: palette, style: style, roles: roles))
            cache[sprite] = img
            return img
        }
    }
}

extension SpriteImage {
    /// The frames of a clip and their `face` crops, each pose drawn once: the
    /// face is cut out of the drawn frame (with the style's margin around it)
    /// instead of being drawn again.
    public static func clipImages(_ sprites: [PixelSprite], face: PixelRect, palette: [RGBA], style: PetRenderStyle,
                                  roles: StyleRoles) -> (body: [CGImage], face: [CGImage]) {
        guard style != .pixelKawaii else {
            return (cgImages(sprites, palette: palette), cgImages(sprites.map { $0.cropped(to: face) }, palette: palette))
        }
        let scale = PetStyleRenderer.scale(style), margin = PetStyleRenderer.margin(style)
        let rect = PixelRect(x: face.x * scale, y: face.y * scale, width: face.width * scale + 2 * margin,
                             height: face.height * scale + 2 * margin)
        var cache: [PixelSprite: (body: CGImage, face: CGImage)] = [:]
        var body: [CGImage] = [], faces: [CGImage] = []
        for sprite in sprites {
            if let hit = cache[sprite] {
                body.append(hit.body)
                faces.append(hit.face)
                continue
            }
            let frame = PetStyleRenderer.render(sprite, palette: palette, style: style, roles: roles)
            guard let whole = cgImage(frame), let cut = cgImage(frame.cropped(to: rect)) else { continue }
            cache[sprite] = (whole, cut)
            body.append(whole)
            faces.append(cut)
        }
        return (body, faces)
    }
}

extension Image {
    /// Home Screen with tinted or clear icons: the pet keeps its colours
    /// (by default the system draws images as a white silhouette there).
    @ViewBuilder
    func fullColorInWidgets() -> some View {
        #if canImport(WidgetKit)
        widgetAccentedRenderingMode(.fullColor)
        #else
        self
        #endif
    }
}

/// A crisp, nearest-neighbour scaled pixel image (smoothed when the image
/// asks for it: the soft render styles).
public struct PixelImageView: View {
    let image: CGImage?
    let size: CGSize

    public init(_ image: CGImage?, size: CGSize) {
        self.image = image
        self.size = size
    }

    public var body: some View {
        if let image {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(image.shouldInterpolate ? .high : .none)
                .fullColorInWidgets()
                .frame(width: size.width, height: size.height)
        } else {
            Color.clear.frame(width: size.width, height: size.height)
        }
    }
}
