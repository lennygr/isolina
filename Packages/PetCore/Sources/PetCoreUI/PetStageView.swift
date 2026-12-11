import PetCore
import SwiftUI

/// In-app pet at 60 fps: the 1 fps frames play twice as fast and the pet
/// bobs and breathes smoothly. With Reduce Motion it stands still.
public struct PetStageView: View {
    let frames: [CGImage]
    let pixels: PixelSize
    let pointsPerPixel: CGFloat
    let epoch: Date
    let framesPerSecond: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(frames: [CGImage], pixels: PixelSize, pointsPerPixel: CGFloat, epoch: Date = .now,
                framesPerSecond: Double = 2) {
        self.frames = frames
        self.pixels = pixels
        self.pointsPerPixel = pointsPerPixel
        self.epoch = epoch
        self.framesPerSecond = framesPerSecond
    }

    public var body: some View {
        let size = CGSize(width: CGFloat(pixels.width) * pointsPerPixel, height: CGFloat(pixels.height) * pointsPerPixel)
        if reduceMotion || frames.count <= 1 {
            PixelImageView(frames.first, size: size)
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSince(epoch)
                let index = Int((t * framesPerSecond).rounded(.down)) % frames.count
                let breathe = sin(t * 2 * .pi / 2.4)
                PixelImageView(frames[max(0, index)], size: size)
                    .scaleEffect(x: 1 - 0.015 * breathe, y: 1 + 0.025 * breathe, anchor: .bottom)
                    .offset(y: -2 * max(0, breathe))
            }
        }
    }
}
