import Foundation

/// The day by the clock: standard times at first, then the person's own
/// (learned from what the phone sees, or set by hand in "My routine").
public struct DayRoutine: Hashable, Sendable, Codable {
    /// Times in minutes after midnight.
    public struct Times: Hashable, Sendable, Codable {
        public var wake: Int
        public var bed: Int
        public var lunch: Int

        public init(wake: Int, bed: Int, lunch: Int) {
            self.wake = wake
            self.bed = bed
            self.lunch = lunch
        }
    }

    public var weekday: Times
    public var weekend: Times
    /// Friday and Saturday nights out, 0:30-3:30.
    public var partyNights = true

    public static let standardWeekday = Times(wake: 6 * 60 + 30, bed: 23 * 60 + 30, lunch: 13 * 60)
    public static let standardWeekend = Times(wake: 9 * 60 + 30, bed: 23 * 60 + 30, lunch: 13 * 60 + 30)
    public static let standard = DayRoutine(weekday: standardWeekday, weekend: standardWeekend)

    public init(weekday: Times, weekend: Times, partyNights: Bool = true) {
        self.weekday = weekday
        self.weekend = weekend
        self.partyNights = partyNights
    }

    public struct Slot: Hashable, Sendable {
        public var start: Int
        public var activity: DayActivity
    }

    /// Saturday and Sunday (`weekday` as `Calendar`: 1 Sunday ... 7 Saturday).
    public static func isWeekend(_ weekday: Int) -> Bool { weekday == 1 || weekday == 7 }

    /// The slots of a day from midnight, in order.
    public func slots(weekday: Int) -> [Slot] {
        let weekend = Self.isWeekend(weekday)
        let t = weekend ? self.weekend : self.weekday
        // Shifts: the morning follows the wake-up, the evening the bedtime.
        let dw = t.wake - (weekend ? Self.standardWeekend.wake : Self.standardWeekday.wake)
        let db = t.bed - (weekend ? Self.standardWeekend.bed : Self.standardWeekday.bed)
        let dl = t.lunch - (weekend ? Self.standardWeekend.lunch : Self.standardWeekday.lunch)
        func at(_ h: Int, _ m: Int, _ shift: Int, _ a: DayActivity) -> Slot { Slot(start: h * 60 + m + shift, activity: a) }
        var s: [Slot] = [Slot(start: 0, activity: .sleeping)]
        // After Friday's and Saturday's nights out.
        if partyNights && weekend {
            s += [at(0, 30, 0, .party), at(3, 30, 0, .sleeping)]
        }
        if weekend {
            let saturday = weekday == 7
            s += [at(9, 30, dw, .wakingUp), at(10, 0, dw, .breakfast), at(11, 0, dw, saturday ? .shopping : .walking),
                  at(13, 30, dl, .lunch), at(14, 30, dl, .nap), at(16, 0, 0, saturday ? .walking : .gaming),
                  at(17, 0, 0, .snack), at(17, 30, 0, .relaxing), at(19, 0, 0, .aperitif), at(20, 30, 0, .dinner),
                  at(21, 30, db, .relaxing), at(23, 30, db, .sleeping)]
        } else {
            // Workouts on Monday, Wednesday and Friday, a walk on the other days.
            let workout = weekday == 2 || weekday == 4 || weekday == 6
            s += [at(6, 30, dw, .wakingUp), at(7, 30, dw, .breakfast), at(8, 30, dw, .idle), at(9, 0, 0, .working),
                  at(13, 0, dl, .lunch), at(14, 0, dl, .working), at(16, 30, 0, .snack), at(17, 0, 0, .working),
                  at(18, 0, 0, workout ? .workout : .walking), at(19, 30, 0, .cooking), at(20, 0, 0, .dinner),
                  at(20, 30, 0, .idle), at(21, 0, 0, .relaxing), at(23, 0, db, .reading), at(23, 30, db, .sleeping)]
        }
        // Kept in order and inside the day whatever the shifts.
        var out: [Slot] = []
        for slot in s {
            let start = max(out.last.map { $0.start + 1 } ?? 0, min(24 * 60 - 1, slot.start))
            if out.last?.activity == slot.activity { continue }
            out.append(Slot(start: start, activity: slot.activity))
        }
        return out
    }

    /// The activity at `minute` of the day, and the minute it ends (nil: midnight).
    public func activity(weekday: Int, minute: Int) -> (activity: DayActivity, until: Int?) {
        let s = slots(weekday: weekday)
        let i = s.lastIndex { $0.start <= minute } ?? 0
        return (s[i].activity, i + 1 < s.count ? s[i + 1].start : nil)
    }
}

/// Learns the routine on the phone: wake-up, bedtime and lunch seen on past
/// days, a weighted mean of the last 4 weeks (newer days count more),
/// weekdays and weekends apart.
public struct DayLearner: Hashable, Sendable, Codable {
    public enum Kind: String, Codable, Hashable, Sendable { case wake, bed, lunch }

    public struct Observation: Hashable, Sendable, Codable {
        public var day: Date
        public var kind: Kind
        /// Minutes after midnight (bedtime after midnight: over 24 h, e.g. 25 h = 1:00).
        public var minute: Int

        public init(day: Date, kind: Kind, minute: Int) {
            self.day = day
            self.kind = kind
            self.minute = minute
        }
    }

    public var observations: [Observation] = []
    /// Set by hand in "My routine": they win over what was learned.
    public var manualWeekday: DayRoutine.Times?
    public var manualWeekend: DayRoutine.Times?

    public static let window: TimeInterval = 28 * 86_400

    public init() {}

    /// One observation per day and kind (the latest wins); older than 4 weeks: forgotten.
    public mutating func add(_ o: Observation, calendar: Calendar = .current) {
        observations.removeAll { $0.kind == o.kind && calendar.isDate($0.day, inSameDayAs: o.day) }
        observations.append(o)
        observations.removeAll { o.day.timeIntervalSince($0.day) > Self.window }
    }

    public func routine(now: Date, calendar: Calendar = .current) -> DayRoutine {
        var r = DayRoutine.standard
        for weekend in [false, true] {
            var t = weekend ? DayRoutine.standardWeekend : DayRoutine.standardWeekday
            for kind in [Kind.wake, .bed, .lunch] {
                let seen = observations.filter {
                    $0.kind == kind && DayRoutine.isWeekend(calendar.component(.weekday, from: $0.day)) == weekend
                        && now.timeIntervalSince($0.day) <= Self.window && now >= $0.day
                }
                // At least 2 days before trusting them.
                guard seen.count >= 2 else { continue }
                var sum = 0.0, weights = 0.0
                for o in seen {
                    let w = max(0.1, 1 - now.timeIntervalSince(o.day) / Self.window)
                    sum += Double(o.minute) * w
                    weights += w
                }
                let mean = Int((sum / weights).rounded())
                switch kind {
                case .wake: t.wake = min(max(mean, 4 * 60), 13 * 60)
                case .bed: t.bed = min(max(mean, 20 * 60), 23 * 60 + 59)
                case .lunch: t.lunch = min(max(mean, 11 * 60 + 30), 15 * 60)
                }
            }
            if weekend { r.weekend = manualWeekend ?? t } else { r.weekday = manualWeekday ?? t }
        }
        return r
    }
}

extension DayLearner {
    /// Bedtime and wake-up from periods of sleep (Health sleep samples, the
    /// Sleep Focus): pieces less than an hour apart are one night; nights of
    /// at least 3 hours that end between 4:00 and 14:00 count.
    public static func sleepObservations(_ periods: [DateInterval], calendar: Calendar = .current) -> [Observation] {
        var nights: [DateInterval] = []
        for p in periods.sorted(by: { $0.start < $1.start }) {
            if let last = nights.last, p.start.timeIntervalSince(last.end) < 3600 {
                nights[nights.count - 1] = DateInterval(start: last.start, end: max(last.end, p.end))
            } else {
                nights.append(p)
            }
        }
        var out: [Observation] = []
        for n in nights where n.duration >= 3 * 3600 {
            let endHour = calendar.component(.hour, from: n.end)
            guard (4..<14).contains(endHour) else { continue }
            let wake = endHour * 60 + calendar.component(.minute, from: n.end)
            out.append(Observation(day: n.end, kind: .wake, minute: wake))
            let startHour = calendar.component(.hour, from: n.start)
            let start = startHour * 60 + calendar.component(.minute, from: n.start)
            if startHour >= 18 {
                out.append(Observation(day: n.start, kind: .bed, minute: start))
            } else if startHour < 4, let before = calendar.date(byAdding: .day, value: -1, to: n.start) {
                out.append(Observation(day: before, kind: .bed, minute: start + 24 * 60))
            }
        }
        return out
    }
}
