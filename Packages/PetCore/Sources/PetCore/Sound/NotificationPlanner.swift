import Foundation

/// How often the pet writes while the app is closed.
public enum PetNotificationFrequency: String, CaseIterable, Codable, Hashable, Sendable {
    case never
    /// One or two a day.
    case fewDaily
    /// Four to six a day.
    case often

    var perDay: ClosedRange<Int> {
        switch self {
        case .never: 0...0
        case .fewDaily: 1...2
        case .often: 4...6
        }
    }
}

/// When the pet's little notes arrive: random moments, never in the quiet
/// hours, rescheduled at every launch.
public enum NotificationPlanner {
    /// Notes at least this far apart.
    public static let spacing: TimeInterval = 40 * 60

    /// Sorted moments over the next `days`, starting 10 minutes after `start`;
    /// at most `limit` (iOS keeps 64 pending notifications per app).
    public static func plan(from start: Date, frequency: PetNotificationFrequency, quiet: QuietHours?,
                            days: Int = 14, limit: Int = 64, calendar: Calendar = .current, seed: UInt64) -> [Date] {
        guard frequency != .never, limit > 0, days > 0 else { return [] }
        var random = SoundRandom(seed: seed)
        let earliest = start.addingTimeInterval(10 * 60), firstDay = calendar.startOfDay(for: start)
        var dates: [Date] = []
        for day in 0..<days {
            guard let dayStart = calendar.date(byAdding: .day, value: day, to: firstDay),
                  let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { continue }
            // Five-minute slots of the day that are allowed.
            let slots = stride(from: dayStart, to: dayEnd, by: 300).filter {
                $0 >= earliest && !(quiet?.contains($0, calendar: calendar) ?? false)
            }
            guard !slots.isEmpty else { continue }
            let range = frequency.perDay
            let wanted = range.lowerBound + Int(random.next() % UInt64(range.count))
            var picked = 0, tries = 0
            while picked < wanted, tries < 60 {
                tries += 1
                let slot = slots[Int(random.next() % UInt64(slots.count))]
                let at = slot.addingTimeInterval(Double(random.next() % 300))
                guard !dates.contains(where: { abs($0.timeIntervalSince(at)) < spacing }) else { continue }
                dates.append(at)
                picked += 1
            }
        }
        return Array(dates.sorted().prefix(limit))
    }
}
