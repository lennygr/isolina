import Foundation
import PetCore
import SwiftUI

/// Fallback: one pose. The pose changes only when the Live Activity content
/// changes, with a soft transition.
public struct StaticPoseAnimator: PetAnimator {
    public init() {}

    @MainActor public func makeView(_ input: PetAnimationInput) -> AnyView {
        let frame = input.frames.indices.contains(input.stillFrame) ? input.frames[input.stillFrame] : input.frames.first
        return AnyView(
            PixelImageView(frame, size: input.size)
                .contentTransition(.opacity)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
        )
    }
}
