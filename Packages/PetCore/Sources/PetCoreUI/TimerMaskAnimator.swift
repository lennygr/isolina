import Foundation
import PetCore
import SwiftUI

/// Public-API animator (App Store safe): every frame is a layer masked by a
/// `Text(timerInterval:)` drawn with a generic "pulse" font in which only one
/// digit value in `period` is an opaque square. Each layer's timer is shifted
/// so that exactly one layer is opaque at any second. ~1 fps, no code running;
/// fast clips add an inverted mask per frame and play at 4 fps.
public struct TimerMaskAnimator: PetAnimator {
    public init() {}

    @MainActor public func makeView(_ input: PetAnimationInput) -> AnyView {
        AnyView(TimerMaskSpriteView(input: input.playable))
    }
}

struct TimerMaskSpriteView: View {
    let input: PetAnimationInput

    var body: some View {
        let n = input.frames.count
        // The opaque square must cover the frame with margin on every side.
        let cell = (max(input.size.width, input.size.height) * 1.25).rounded(.up)
        if n > 1, MaskLab.options.contains("nomask") {
            ZStack {
                ForEach(0..<n, id: \.self) { i in
                    LabLayer(frames: input.frames, index: i, size: input.size)
                }
            }
            .frame(width: input.size.width, height: input.size.height)
        } else if input.isFast, MaskLab.options.contains("single") {
            let cycle = n / TimerMaskSchedule.fastRate
            ZStack {
                ForEach(0..<n, id: \.self) { i in
                    let starts = TimerMaskSchedule.fastTimerStarts(epoch: input.epoch, index: i, frames: n)
                    LabLayer(frames: input.frames, index: i, size: input.size)
                        .mask {
                            PulseMask(start: starts.on, period: cycle)
                                .frame(width: cell, height: cell)
                        }
                }
            }
            .frame(width: input.size.width, height: input.size.height)
        } else if input.isFast {
            // 4 fps: frame i opens with the pulse timer and closes a quarter of
            // a second later with the inverted one.
            let cycle = n / TimerMaskSchedule.fastRate
            ZStack {
                ForEach(0..<n, id: \.self) { i in
                    let starts = TimerMaskSchedule.fastTimerStarts(epoch: input.epoch, index: i, frames: n)
                    LabLayer(frames: input.frames, index: i, size: input.size)
                        .mask {
                            PulseMask(start: starts.on, period: cycle)
                                .frame(width: cell, height: cell)
                        }
                        .mask {
                            PulseMask(start: starts.off, period: cycle, inverted: true)
                                .frame(width: cell, height: cell)
                        }
                }
            }
            .frame(width: input.size.width, height: input.size.height)
        } else if n > 1, input.fps == 1, TimerMaskSchedule.isAnimatable(cycle: n) {
            ZStack {
                ForEach(0..<n, id: \.self) { step in
                    if MaskLab.options.contains("nogeo") {
                        LabLayer(frames: input.frames, index: step, size: input.size)
                            .mask {
                                FixedPulseMask(start: TimerMaskSchedule.timerStart(epoch: input.epoch, step: step,
                                                                                   cycle: n),
                                               period: n, side: cell)
                            }
                    } else {
                    LabLayer(frames: input.frames, index: step, size: input.size)
                        .mask {
                            PulseMask(start: TimerMaskSchedule.timerStart(epoch: input.epoch, step: step, cycle: n),
                                      period: n)
                                .frame(width: cell, height: cell)
                        }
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

/// A timer whose last digit is a full square once every `period` seconds,
/// filling the proposed square.
///
/// Layout of the pattern known to work in the system renderer of widgets and
/// Live Activities (Bryce Bostwick, "WidgetAnimation", MIT): `Text(date,
/// style: .timer)` in a frame nine cells wide, trailing aligned and shifted so
/// that the last character lands on the cell, inside a clipped GeometryReader.
/// The system lays live timers out at the full width it is offered, so the
/// text is not sized with `.fixedSize()`: version 1 did that, and on device
/// its masked frames did not show in the real Dynamic Island.
public struct PulseMask: View {
    let start: Date
    let period: Int
    let inverted: Bool

    /// `inverted`: opaque exactly when the plain mask is not.
    public init(start: Date, period: Int, inverted: Bool = false) {
        self.start = start
        self.period = period
        self.inverted = inverted
    }

    public var body: some View {
        GeometryReader { geo in
            let s = max(geo.size.width, geo.size.height)
            Text(start, style: .timer)
                .font(.custom(TimerMaskSchedule.fontName(period: period, inverted: inverted), fixedSize: s))
                .frame(width: s * 9, height: s, alignment: .trailing)
                .multilineTextAlignment(.trailing)
                .offset(x: -s * 8)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Like `PulseMask`, but the last digit is the tenths of a stopwatch
/// (`SystemFormatStyle.Stopwatch`, public since iOS 18): it changes ten times
/// a second if the system renderer honours sub-second precision. The pulse
/// fonts already fit: separators are empty and have no width. Under test
/// (`fpsProbe`): no animator uses it yet.
public struct TenthsPulseMask: View {
    let start: Date
    let period: Int

    public init(start: Date, period: Int) {
        self.start = start
        self.period = period
    }

    public var body: some View {
        GeometryReader { geo in
            let s = max(geo.size.width, geo.size.height)
            Text(.currentDate, format: .stopwatch(startingAt: start, maxPrecision: .milliseconds(100)))
                .font(.custom(TimerMaskSchedule.fontName(period: period), fixedSize: s))
                .frame(width: s * 9, height: s, alignment: .trailing)
                .multilineTextAlignment(.trailing)
                .offset(x: -s * 8)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Version 1 of the mask, kept only for the side-by-side test in Diagnostics.
public struct LegacyPulseMask: View {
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
            .frame(width: cell, height: cell, alignment: .trailing)
            .environment(\.layoutDirection, .leftToRight)
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .accessibilityHidden(true)
    }
}
