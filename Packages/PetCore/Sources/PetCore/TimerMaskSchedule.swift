import Foundation

/// Timing math shared by the timer-mask animator, the in-app previews and the
/// tests. Keep in sync with `Tools/fontgen/make_pulse_fonts.py`.
public enum TimerMaskSchedule {
    /// Periods with a pulse font. They divide 10 so cycles never glitch when
    /// the timer's minutes change.
    public static let fontPeriods: [Int] = [2, 5, 10]
    /// Timers run for a day, longer than any Live Activity can live.
    public static let timerSpan: TimeInterval = 86_400

    /// `inverted`: the font opaque exactly where the pulse font is empty.
    public static func fontName(period: Int, inverted: Bool = false) -> String {
        "IsolinaPulse\(inverted ? "Not" : "")\(period)-Regular"
    }

    public static func fontFileName(period: Int, inverted: Bool = false) -> String {
        "IsolinaPulse\(inverted ? "Not" : "")\(period).ttf"
    }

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

    /// Mirrors the font: the last digit of the timer is opaque iff digit % period == 0
    /// (the inverted font: iff it is not).
    public static func pulseIsOpaque(elapsedSeconds: Int, period: Int, inverted: Bool = false) -> Bool {
        let digit = ((elapsedSeconds % 10) + 10) % 10
        return (digit % period == 0) != inverted
    }

    // MARK: 4 frames per second

    /// Frames per second of fast clips: each frame shows for a quarter of a second.
    public static let fastRate = 4
    /// Taken off fast timer starts: a quarter-second offset could put a start in
    /// the future, and that timer would count down. A multiple of every period,
    /// so the phase does not change.
    static let fastLead: TimeInterval = 10

    /// A fast clip has `fastRate` frames for each second of a cycle with a pulse font.
    public static func isFastAnimatable(frames n: Int) -> Bool {
        n > 0 && n % fastRate == 0 && fontPeriods.contains(n / fastRate)
    }

    /// Starts of the two timers that reveal frame `index` of a fast clip of `n`
    /// frames: the pulse timer opens it at `on`, the inverted one closes it a
    /// quarter of a second later. If the system rendered timers only on whole
    /// seconds, only the first frame of each second would show: 1 fps, never blank.
    public static func fastTimerStarts(epoch: Date, index: Int, frames n: Int) -> (on: Date, off: Date) {
        let cycle = max(1, n / fastRate)
        let quarter = Double(((index % fastRate) + fastRate) % fastRate) / Double(fastRate)
        let on = timerStart(epoch: epoch, step: index / fastRate, cycle: cycle)
            .addingTimeInterval(quarter - fastLead)
        return (on, on.addingTimeInterval(1 / Double(fastRate)))
    }

    /// The frame shown at `date` by a clip of `n` frames at `fps` frames per second.
    public static func frame(at date: Date, epoch: Date, frames n: Int, fps: Int) -> Int {
        guard n > 0 else { return 0 }
        let t = Int((date.timeIntervalSince(epoch.flooredToSecond) * Double(max(1, fps))).rounded(.down))
        return ((t % n) + n) % n
    }
}
