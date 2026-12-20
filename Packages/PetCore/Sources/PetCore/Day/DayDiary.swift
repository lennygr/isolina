import Foundation

/// "Today with Nuvola": what the pet did, when and why. 7 days, on the phone only.
public struct DayDiary: Hashable, Sendable, Codable {
    public struct Entry: Hashable, Sendable, Codable {
        public var at: Date
        public var activity: DayActivity
        public var reason: DayReason

        public init(at: Date, activity: DayActivity, reason: DayReason) {
            self.at = at
            self.activity = activity
            self.reason = reason
        }
    }

    public var entries: [Entry] = []
    public static let keep: TimeInterval = 7 * 86_400

    public init() {}

    /// Adds `decision` if the activity changed; forgets entries over 7 days old.
    public mutating func record(_ decision: DayDecision, at date: Date) {
        if entries.last?.activity != decision.activity || entries.last?.reason != decision.reason {
            entries.append(Entry(at: date, activity: decision.activity, reason: decision.reason))
        }
        entries.removeAll { date.timeIntervalSince($0.at) > Self.keep }
    }

    /// The entries of the day of `date`.
    public func day(_ date: Date, calendar: Calendar = .current) -> [Entry] {
        entries.filter { calendar.isDate($0.at, inSameDayAs: date) }
    }
}
