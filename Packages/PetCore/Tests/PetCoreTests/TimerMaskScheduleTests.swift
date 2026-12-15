import Foundation
import Testing
@testable import PetCore

@Suite("TimerMask schedule")
struct TimerMaskScheduleTests {
    /// At every second exactly one layer is opaque, and it is the current step.
    @Test(arguments: TimerMaskSchedule.fontPeriods)
    func exactlyOneLayerVisible(cycle: Int) {
        let epoch = Date(timeIntervalSinceReferenceDate: 800_000_000.6)
        for second in 0..<200 {
            let now = epoch.flooredToSecond.addingTimeInterval(Double(second) + 0.5)
            var visible: [Int] = []
            for step in 0..<cycle {
                let start = TimerMaskSchedule.timerStart(epoch: epoch, step: step, cycle: cycle)
                let elapsed = Int(now.timeIntervalSince(start).rounded(.down))
                if TimerMaskSchedule.pulseIsOpaque(elapsedSeconds: elapsed, period: cycle) { visible.append(step) }
            }
            #expect(visible == [TimerMaskSchedule.step(at: now, epoch: epoch, cycle: cycle)], "second \(second)")
        }
    }

    @Test func periodsDivideTen() {
        for p in TimerMaskSchedule.fontPeriods { #expect(10 % p == 0) }
        #expect(!TimerMaskSchedule.isAnimatable(cycle: 3))
    }

    @Test func fontNamesMatchGenerator() {
        #expect(TimerMaskSchedule.fontName(period: 5) == "IsolinaPulse5-Regular")
        #expect(TimerMaskSchedule.fontFileName(period: 10) == "IsolinaPulse10.ttf")
        #expect(TimerMaskSchedule.fontName(period: 2, inverted: true) == "IsolinaPulseNot2-Regular")
        #expect(TimerMaskSchedule.fontFileName(period: 5, inverted: true) == "IsolinaPulseNot5.ttf")
    }

    /// Whether a fast frame shows at `now`: inside both of its masks.
    static func fastVisible(_ index: Int, frames n: Int, epoch: Date, at now: Date,
                            rate: Int = TimerMaskSchedule.fastRate) -> Bool {
        let cycle = n / rate
        let starts = TimerMaskSchedule.fastTimerStarts(epoch: epoch, index: index, frames: n, rate: rate)
        #expect(starts.on < epoch, "timers must count up")
        let on = Int(now.timeIntervalSince(starts.on).rounded(.down))
        let off = Int(now.timeIntervalSince(starts.off).rounded(.down))
        return TimerMaskSchedule.pulseIsOpaque(elapsedSeconds: on, period: cycle)
            && TimerMaskSchedule.pulseIsOpaque(elapsedSeconds: off, period: cycle, inverted: true)
    }

    /// At every instant exactly one frame of a fast clip shows, each for a quarter second.
    @Test(arguments: TimerMaskSchedule.fontPeriods)
    func fastShowsOneFramePerQuarter(cycle: Int) {
        let n = cycle * TimerMaskSchedule.fastRate
        #expect(TimerMaskSchedule.isFastAnimatable(frames: n))
        let epoch = Date(timeIntervalSinceReferenceDate: 800_000_000.6)
        for eighth in 0..<(n * 2 * 3) {
            let now = epoch.flooredToSecond.addingTimeInterval(Double(eighth) / 8 + 1 / 16)
            let visible = (0..<n).filter { Self.fastVisible($0, frames: n, epoch: epoch, at: now) }
            #expect(visible == [TimerMaskSchedule.frame(at: now, epoch: epoch, frames: n, fps: 4)], "t \(eighth)/8")
            #expect(visible == [(eighth / 2) % n])
        }
    }

    /// The Live Activity's 2 fps: at every instant exactly one frame, each for half a second.
    @Test(arguments: TimerMaskSchedule.fontPeriods)
    func islandShowsOneFramePerHalfSecond(cycle: Int) {
        let rate = TimerMaskSchedule.islandFastRate
        let n = cycle * rate
        #expect(TimerMaskSchedule.isFastAnimatable(frames: n, rate: rate))
        let epoch = Date(timeIntervalSinceReferenceDate: 800_000_000.6)
        for eighth in 0..<(n * 4 * 3) {
            let now = epoch.flooredToSecond.addingTimeInterval(Double(eighth) / 8 + 1 / 16)
            let visible = (0..<n).filter { Self.fastVisible($0, frames: n, epoch: epoch, at: now, rate: rate) }
            #expect(visible == [TimerMaskSchedule.frame(at: now, epoch: epoch, frames: n, fps: rate)], "t \(eighth)/8")
            #expect(visible == [(eighth / 4) % n])
        }
    }

    /// Rendered only on whole seconds, a fast clip falls back to the first
    /// frame of each second: never blank, never two frames.
    @Test func fastDegradesToWholeSeconds() {
        let n = 8
        let epoch = Date(timeIntervalSinceReferenceDate: 800_000_000.2)
        for second in 0..<20 {
            let now = epoch.flooredToSecond.addingTimeInterval(Double(second) + 0.001)
            let visible = (0..<n).filter { Self.fastVisible($0, frames: n, epoch: epoch, at: now) }
            #expect(visible == [(second * 4) % n])
        }
    }

    @Test func fastClipSizes() {
        #expect(!TimerMaskSchedule.isFastAnimatable(frames: 4))
        #expect(!TimerMaskSchedule.isFastAnimatable(frames: 12))
        #expect(TimerMaskSchedule.isFastAnimatable(frames: 20))
        // 2 fps (Live Activity): an 8-frame clip becomes 4 frames, Nuvola's 20 become 10.
        #expect(TimerMaskSchedule.isFastAnimatable(frames: 4, rate: 2))
        #expect(TimerMaskSchedule.isFastAnimatable(frames: 10, rate: 2))
        #expect(!TimerMaskSchedule.isFastAnimatable(frames: 6, rate: 2))
        #expect(TimerMaskSchedule.frame(at: Date(timeIntervalSinceReferenceDate: 3.3), epoch: .init(timeIntervalSinceReferenceDate: 0),
                                        frames: 5, fps: 1) == 3)
    }
}
