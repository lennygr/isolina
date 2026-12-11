import Foundation

/// Timing math shared by the timer-mask animator, the in-app previews and the
/// tests. Keep in sync with `Tools/fontgen/make_pulse_fonts.py`.
public enum TimerMaskSchedule {
    /// Periods with a pulse font. They divide 10 so cycles never glitch when
    /// the timer's minutes change.
    public static let fontPeriods: [Int] = [2, 5, 10]
    /// Timers run for a day, longer than any Live Activity can live.
    public static let timerSpan: TimeInterval = 86_400

    public static func fontName(period: Int) -> String { "IsolinaPulse\(period)-Regular" }
    public static func fontFileName(period: Int) -> String { "IsolinaPulse\(period).ttf" }

    public static func isAnimatable(cycle: Int) -> Bool { fontPeriods.contains(cycle) }

    /// Seconds by which the timer of `step` runs ahead.
    public static func shift(step: Int, cycle: Int) -> Int {
        guard cycle > 0 else { return 0 }
        return (cycle - step % cycle) % cycle
    }

    /// Start date of the timer that reveals `step` once every `cycle` seconds.
    public static func timerStart(epoch: Date, step: Int, cycle: Int) -> Date {
        epoch.flooredToSecond.addingTimeInterval(-Double(shift(step: step, cycle: cycle)))
    }

    /// The step shown at `date` (what the masks reveal).
    public static func step(at date: Date, epoch: Date, cycle: Int) -> Int {
        guard cycle > 0 else { return 0 }
        let t = Int(date.timeIntervalSince(epoch.flooredToSecond).rounded(.down))
        return ((t % cycle) + cycle) % cycle
    }

    /// Mirrors the font: the last digit of the timer is opaque iff digit % period == 0.
    public static func pulseIsOpaque(elapsedSeconds: Int, period: Int) -> Bool {
        let digit = ((elapsedSeconds % 10) + 10) % 10
        return digit % period == 0
    }
}
