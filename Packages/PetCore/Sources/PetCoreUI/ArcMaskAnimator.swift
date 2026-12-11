import Foundation
import PetCore
import SwiftUI

// Smooth animator based on rotating arc masks. The rotation needs SwiftUI's
// clock-hand rotation effect, which is NOT public API (and is no longer in the
// public SwiftUI interface of Xcode 26.6 / 27.1). It is compiled only with the
// SMOOTH_PRIVATE_API flag, which must stay off for App Store builds.
#if SMOOTH_PRIVATE_API

/// A modifier that keeps rotating `content` once every `period` seconds
/// without code running (to be provided by a clock-hand rotation wrapper).
public protocol ClockRotationProvider {
    @MainActor func rotating(_ content: AnyView, period: TimeInterval, anchor: UnitPoint) -> AnyView
}

public struct ArcMaskAnimator: PetAnimator {
    /// Set by the app when a clock-hand rotation wrapper is linked.
    nonisolated(unsafe) public static var provider: (any ClockRotationProvider)?

    let provider: any ClockRotationProvider
    /// Frames per second while sweeping.
    public var fps: Double = 4

    public static func makeIfAvailable() -> ArcMaskAnimator? {
        provider.map { ArcMaskAnimator(provider: $0) }
    }

    @MainActor public func makeView(_ input: PetAnimationInput) -> AnyView {
        let n = max(1, input.frames.count)
        let period = Double(n) / fps
        let radius = max(input.size.width, input.size.height) * 50
        let sliceDegrees = 360 / Double(n)
        return AnyView(
            ZStack {
                ForEach(0..<n, id: \.self) { i in
                    PixelImageView(input.frames[i], size: input.size)
                        .mask {
                            provider.rotating(
                                AnyView(ArcSlice(start: .degrees(sliceDegrees * Double(i)), sweep: .degrees(sliceDegrees))
                                    .frame(width: radius * 2, height: radius * 2)
                                    .offset(y: radius)),
                                period: period, anchor: .center)
                        }
                }
            }
            .frame(width: input.size.width, height: input.size.height)
            .clipped()
        )
    }
}

/// A pie slice: with a huge radius it behaves like a straight wipe.
struct ArcSlice: Shape {
    var start: Angle
    var sweep: Angle

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        p.move(to: c)
        p.addArc(center: c, radius: rect.width / 2, startAngle: start - .degrees(90),
                 endAngle: start + sweep - .degrees(90), clockwise: false)
        p.closeSubpath()
        return p
    }
}

#endif
