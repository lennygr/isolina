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
    }
}
