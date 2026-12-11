import Foundation

/// Hours in which the pet should not wake the user (may wrap midnight).
public struct QuietHours: Codable, Hashable, Sendable {
    public var startHour: Int
    public var endHour: Int

    public init(startHour: Int, endHour: Int) {
        self.startHour = startHour
        self.endHour = endHour
    }

    public static let night = QuietHours(startHour: 22, endHour: 8)

    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        let h = calendar.component(.hour, from: date)
        if startHour == endHour { return false }
        return startHour < endHour ? (h >= startHour && h < endHour) : (h >= startHour || h < endHour)
    }

    /// First `endHour:00` strictly after `date`.
    public func nextEnd(after date: Date, calendar: Calendar) -> Date {
        let comps = DateComponents(hour: endHour, minute: 0, second: 0)
        return calendar.nextDate(after: date, matching: comps, matchingPolicy: .nextTime) ?? date
    }
}

/// System limits of Live Activities and how Isolina copes with them.
public enum LiveActivityPolicy {
    /// A Live Activity stays in the Dynamic Island for at most 8 hours...
    public static let maxActiveDuration: TimeInterval = 8 * 3600
    /// ...and on the Lock Screen for at most 4 more hours.
    public static let lockScreenGrace: TimeInterval = 4 * 3600
    /// When the app comes to the foreground, an activity older than this is
    /// replaced by a fresh one (resetting the 8 hour clock).
    public static let refreshAge: TimeInterval = 2 * 3600

    /// When the system ends the activity started at `start`.
    public static func expiry(of start: Date) -> Date {
        start.addingTimeInterval(maxActiveDuration)
    }

    /// When a scheduled successor should start: at expiry, or at the end of
    /// the quiet hours if expiry falls inside them.
    public static func successorStart(after start: Date, quiet: QuietHours?, calendar: Calendar) -> Date {
        let candidate = expiry(of: start)
        guard let quiet, quiet.contains(candidate, calendar: calendar) else { return candidate }
        return quiet.nextEnd(after: candidate, calendar: calendar)
    }
}
