import Foundation
import PetCore
import SwiftUI

/// What an animator needs: `fps` frames per second of the cycle.
public struct PetAnimationInput {
    public var frames: [CGImage]
    /// Display size in points.
    public var size: CGSize
    /// Whole-second reference shared by every layer and presentation.
    public var epoch: Date
    /// Frame shown when not animating.
    public var stillFrame: Int
    /// 1, or `TimerMaskSchedule.fastRate` for fast clips (`islandFastRate` in
    /// the Live Activity).
    public var fps: Int

    public init(frames: [CGImage], size: CGSize, epoch: Date, stillFrame: Int = 0, fps: Int = 1) {
        self.frames = frames
        self.size = size
        self.epoch = epoch
        self.stillFrame = stillFrame
        self.fps = fps
    }

    public var cycle: Int { frames.count }

    /// A fast clip the timer masks can play at `fps` (4, or 2 in the Live Activity).
    public var isFast: Bool {
        frames.count > 1 && fps > 1 && TimerMaskSchedule.isFastAnimatable(frames: frames.count, rate: fps)
    }

    /// The same animation at 1 fps: the first frame of every second.
    public var wholeSeconds: PetAnimationInput {
        guard fps > 1 else { return self }
        var copy = self
        copy.frames = stride(from: 0, to: frames.count, by: fps).map { frames[$0] }
        copy.stillFrame = stillFrame / fps
        copy.fps = 1
        return copy
    }

    /// `self`, or `wholeSeconds` where 4 fps cannot play (inverted pulse fonts missing).
    public var playable: PetAnimationInput { fps > 1 && !PulseFonts.fastAvailable ? wholeSeconds : self }
}

/// Draws an animated pet without running code (Live Activities only re-render
/// what the system animates by itself).
public protocol PetAnimator {
    @MainActor func makeView(_ input: PetAnimationInput) -> AnyView
}

public enum PetAnimators {
    /// False when the pulse fonts are missing in this process: the timer
    /// masks would become digit-shaped holes, so the pet stands still instead.
    /// Still is better than invisible.
    public static var timerAvailable: Bool { PulseFonts.allAvailable }

    /// The animator for `mode`; unavailable modes fall back to the timer, and
    /// the timer to a still pose.
    public static func animator(for mode: PetAnimationMode) -> any PetAnimator {
        switch mode {
        case .timer: return timerAvailable ? TimerMaskAnimator() : StaticPoseAnimator()
        case .still: return StaticPoseAnimator()
        case .smooth:
            #if SMOOTH_PRIVATE_API
            if let animator = ArcMaskAnimator.makeIfAvailable() { return animator }
            #endif
            return timerAvailable ? TimerMaskAnimator() : StaticPoseAnimator()
        }
    }

    /// Modes compiled into this build.
    public static var availableModes: [PetAnimationMode] {
        #if SMOOTH_PRIVATE_API
        return ArcMaskAnimator.makeIfAvailable() == nil ? [.timer, .still] : [.timer, .smooth, .still]
        #else
        return [.timer, .still]
        #endif
    }
}

/// Animated sprite using the animator of `mode`. Inside the app (environment
/// `petLivePreview`) the frames are driven by code instead, at the same
/// seconds as in the island: apps can run code, Live Activities cannot.
public struct PetSpriteView: View {
    let input: PetAnimationInput
    let mode: PetAnimationMode
    @Environment(\.petLivePreview) private var livePreview

    public init(_ input: PetAnimationInput, mode: PetAnimationMode) {
        self.input = input
        self.mode = mode
    }

    public var body: some View {
        if livePreview {
            LiveFrameView(input: input.playable, animated: mode != .still && PetAnimators.timerAvailable)
        } else {
            PetAnimators.animator(for: mode).makeView(input)
        }
    }
}

/// The island's frames played by a `TimelineView` (in-app previews).
struct LiveFrameView: View {
    let input: PetAnimationInput
    let animated: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let n = input.frames.count
        if !animated || reduceMotion || n <= 1 {
            PixelImageView(input.frames.indices.contains(input.stillFrame) ? input.frames[input.stillFrame]
                                                                            : input.frames.first,
                           size: input.size)
        } else {
            TimelineView(.periodic(from: input.epoch, by: 1 / Double(max(1, input.fps)))) { context in
                let i = TimerMaskSchedule.frame(at: context.date, epoch: input.epoch, frames: n, fps: input.fps)
                PixelImageView(input.frames[i], size: input.size)
            }
        }
    }
}

private struct PetLivePreviewKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// True in the app: pet sprites animate with code, not with timer masks.
    var petLivePreview: Bool {
        get { self[PetLivePreviewKey.self] }
        set { self[PetLivePreviewKey.self] = newValue }
    }
}
