import CoreGraphics
import PetCore
import SwiftUI

/// CI memory lab (branch memlab only): rendering variants of the timer-mask
/// layers, chosen by the widget for the variant it measures.
public enum MaskLab {
    nonisolated(unsafe) public static var options: Set<String> = []

    /// "plain": the default system design instead of SF Rounded.
    static var design: Font.Design { options.contains("plain") ? .default : .rounded }

    nonisolated(unsafe) static var sheets: [[ObjectIdentifier]: (image: CGImage, slot: [Int], count: Int)] = [:]
    nonisolated(unsafe) static var scaled: [String: CGImage] = [:]

    /// The unique frames side by side, and where each frame sits.
    static func sheet(_ frames: [CGImage]) -> (image: CGImage, slot: [Int], count: Int)? {
        let key = frames.map(ObjectIdentifier.init)
        if let hit = sheets[key] { return hit }
        guard let first = frames.first else { return nil }
        var unique: [ObjectIdentifier] = []
        var slot: [Int] = []
        for f in frames {
            let id = ObjectIdentifier(f)
            if let i = unique.firstIndex(of: id) { slot.append(i) } else { unique.append(id); slot.append(unique.count - 1) }
        }
        let w = first.width, h = first.height
        guard let ctx = CGContext(data: nil, width: w * unique.count, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .none
        var drawn = Set<Int>()
        for (i, f) in frames.enumerated() where !drawn.contains(slot[i]) {
            drawn.insert(slot[i])
            ctx.draw(f, in: CGRect(x: slot[i] * w, y: 0, width: w, height: h))
        }
        guard let image = ctx.makeImage() else { return nil }
        let out = (image, slot, unique.count)
        sheets[key] = out
        return out
    }

    /// `image` redrawn at the pixel size it is shown at.
    static func slotImage(_ image: CGImage, size: CGSize, scale: CGFloat) -> CGImage {
        let w = max(1, Int((size.width * scale).rounded())), h = max(1, Int((size.height * scale).rounded()))
        let key = "\(ObjectIdentifier(image).hashValue)-\(w)x\(h)"
        if let hit = scaled[key] { return hit }
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.interpolationQuality = image.shouldInterpolate ? .high : .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let out = ctx.makeImage() ?? image
        scaled[key] = out
        return out
    }
}

/// One layer of the timer-mask animator in the lab's variant.
struct LabLayer: View {
    let frames: [CGImage]
    let index: Int
    let size: CGSize
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let o = MaskLab.options
        if o.contains("maskonly") {
            Color.pink.frame(width: size.width, height: size.height)
        } else if o.contains("sheet"), let sheet = MaskLab.sheet(frames) {
            Image(decorative: sheet.image, scale: 1)
                .resizable()
                .interpolation(frames[index].shouldInterpolate ? .high : .none)
                .frame(width: size.width * CGFloat(sheet.count), height: size.height)
                .offset(x: -size.width * CGFloat(sheet.slot[index]))
                .frame(width: size.width, height: size.height, alignment: .leading)
                .clipped()
        } else if o.contains("slot") {
            Image(decorative: MaskLab.slotImage(frames[index], size: size, scale: displayScale), scale: displayScale)
                .frame(width: size.width, height: size.height)
        } else {
            PixelImageView(frames[index], size: size)
        }
    }
}

/// `PulseMask` without the GeometryReader: the side is known.
struct FixedPulseMask: View {
    let start: Date
    let period: Int
    let side: CGFloat

    var body: some View {
        Text(start, style: .timer)
            .font(.custom(TimerMaskSchedule.fontName(period: period), fixedSize: side))
            .frame(width: side * 9, height: side, alignment: .trailing)
            .multilineTextAlignment(.trailing)
            .offset(x: -side * 8)
            .frame(width: side, height: side, alignment: .leading)
            .clipped()
            .accessibilityHidden(true)
    }
}
