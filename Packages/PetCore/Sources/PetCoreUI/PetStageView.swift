import PetCore
import SwiftUI

/// In-app pet at 60 fps: the 1 fps frames play twice as fast and the pet
/// bobs and breathes smoothly. With Reduce Motion the frames still play, at
/// half speed, without breathing or bobbing (as the wandering pet).
public struct PetStageView: View {
    let frames: [CGImage]
    let pixels: PixelSize
    let pointsPerPixel: CGFloat
    let epoch: Date
    let framesPerSecond: Double
    /// As with Reduce Motion (UI tests).
    let calm: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(frames: [CGImage], pixels: PixelSize, pointsPerPixel: CGFloat, epoch: Date = .now,
                framesPerSecond: Double = 2, calm: Bool = false) {
        self.calm = calm
        self.frames = frames
        self.pixels = pixels
        self.pointsPerPixel = pointsPerPixel
        self.epoch = epoch
        self.framesPerSecond = framesPerSecond
    }

    public var body: some View {
        let size = CGSize(width: CGFloat(pixels.width) * pointsPerPixel, height: CGFloat(pixels.height) * pointsPerPixel)
        if frames.count <= 1 {
            PixelImageView(frames.first, size: size)
        } else if reduceMotion || calm {
            let rate = max(1, framesPerSecond / 2)
            TimelineView(.periodic(from: epoch, by: 1 / rate)) { context in
                let t = context.date.timeIntervalSince(epoch)
                PixelImageView(frames[max(0, Int((t * rate).rounded(.down)) % frames.count)], size: size)
            }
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
