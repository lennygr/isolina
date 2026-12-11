import Foundation
import Testing
@testable import PetCore

@Suite("Live Activity policy")
struct LiveActivityPolicyTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Rome")!
        return c
    }

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func successorStartsAtExpiryDuringTheDay() {
        let start = date(10, 9, 15)
        #expect(LiveActivityPolicy.successorStart(after: start, quiet: .night, calendar: calendar) == date(10, 17, 15))
    }

    @Test func successorWaitsForTheMorning() {
        let start = date(10, 18, 30)
        #expect(LiveActivityPolicy.successorStart(after: start, quiet: .night, calendar: calendar) == date(11, 8))
        let lateStart = date(11, 1)
        #expect(LiveActivityPolicy.successorStart(after: lateStart, quiet: .night, calendar: calendar) == date(11, 9))
    }

    @Test func noQuietHours() {
        let start = date(10, 18, 30)
        #expect(LiveActivityPolicy.successorStart(after: start, quiet: nil, calendar: calendar) == date(11, 2, 30))
    }

    @Test func quietHoursWrapMidnight() {
        let q = QuietHours.night
        #expect(q.contains(date(10, 23), calendar: calendar))
        #expect(q.contains(date(10, 3), calendar: calendar))
        #expect(!q.contains(date(10, 8), calendar: calendar))
        #expect(!q.contains(date(10, 21, 59), calendar: calendar))
        let day = QuietHours(startHour: 13, endHour: 15)
        #expect(day.contains(date(10, 14), calendar: calendar))
        #expect(!day.contains(date(10, 15), calendar: calendar))
        #expect(!QuietHours(startHour: 9, endHour: 9).contains(date(10, 9), calendar: calendar))
    }
}
