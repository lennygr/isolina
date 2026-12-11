import Foundation
import PetCore
import SwiftUI

/// What an animator needs: one frame per second of the cycle.
public struct PetAnimationInput {
    public var frames: [CGImage]
    /// Display size in points.
    public var size: CGSize
    /// Whole-second reference shared by every layer and presentation.
    public var epoch: Date
    /// Frame shown when not animating.
    public var stillFrame: Int

    public init(frames: [CGImage], size: CGSize, epoch: Date, stillFrame: Int = 0) {
        self.frames = frames
        self.size = size
        self.epoch = epoch
        self.stillFrame = stillFrame
    }

    public var cycle: Int { frames.count }
}

/// Draws an animated pet without running code (Live Activities only re-render
/// what the system animates by itself).
public protocol PetAnimator {
    @MainActor func makeView(_ input: PetAnimationInput) -> AnyView
}

public enum PetAnimators {
    /// The animator for `mode`; unavailable modes fall back to the timer.
    public static func animator(for mode: PetAnimationMode) -> any PetAnimator {
        switch mode {
        case .timer: return TimerMaskAnimator()
        case .still: return StaticPoseAnimator()
        case .smooth:
            #if SMOOTH_PRIVATE_API
            if let animator = ArcMaskAnimator.makeIfAvailable() { return animator }
            #endif
            return TimerMaskAnimator()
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

/// Animated sprite using the animator of `mode`.
public struct PetSpriteView: View {
    let input: PetAnimationInput
    let mode: PetAnimationMode

    public init(_ input: PetAnimationInput, mode: PetAnimationMode) {
        self.input = input
        self.mode = mode
    }

    public var body: some View {
        PetAnimators.animator(for: mode).makeView(input)
    }
}
