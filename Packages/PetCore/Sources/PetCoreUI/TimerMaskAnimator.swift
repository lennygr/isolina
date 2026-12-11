import Foundation
import PetCore
import SwiftUI

/// Public-API animator (App Store safe): every frame is a layer masked by a
/// `Text(timerInterval:)` drawn with a generic "pulse" font in which only one
/// digit value in `period` is an opaque square. Each layer's timer is shifted
/// so that exactly one layer is opaque at any second. ~1 fps, no code running.
public struct TimerMaskAnimator: PetAnimator {
    public init() {}

    @MainActor public func makeView(_ input: PetAnimationInput) -> AnyView {
        AnyView(TimerMaskSpriteView(input: input))
    }
}

struct TimerMaskSpriteView: View {
    let input: PetAnimationInput

    var body: some View {
        let n = input.frames.count
        if n > 1, TimerMaskSchedule.isAnimatable(cycle: n) {
            // The opaque square must cover the frame with margin on every side.
            let cell = (max(input.size.width, input.size.height) * 1.25).rounded(.up)
            ZStack {
                ForEach(0..<n, id: \.self) { step in
                    PixelImageView(input.frames[step], size: input.size)
                        .mask {
                            PulseMask(start: TimerMaskSchedule.timerStart(epoch: input.epoch, step: step, cycle: n),
                                      period: n, cell: cell)
                        }
                }
            }
            .frame(width: input.size.width, height: input.size.height)
        } else {
            PixelImageView(input.frames.indices.contains(input.stillFrame) ? input.frames[input.stillFrame]
                                                                            : input.frames.first,
                           size: input.size)
        }
    }
}

/// A timer whose last digit is a full square once every `period` seconds.
public struct PulseMask: View {
    let start: Date
    let period: Int
    let cell: CGFloat

    public init(start: Date, period: Int, cell: CGFloat) {
        self.start = start
        self.period = period
        self.cell = cell
    }

    public var body: some View {
        Text(timerInterval: start...start.addingTimeInterval(TimerMaskSchedule.timerSpan),
             countsDown: false, showsHours: false)
            .font(.custom(TimerMaskSchedule.fontName(period: period), fixedSize: cell))
            .lineLimit(1)
            .fixedSize()
            .contentTransition(.identity)
            // Only the last character (units of the seconds) stays in the cell.
            .frame(width: cell, height: cell, alignment: .trailing)
            .environment(\.layoutDirection, .leftToRight)
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .accessibilityHidden(true)
    }
}
