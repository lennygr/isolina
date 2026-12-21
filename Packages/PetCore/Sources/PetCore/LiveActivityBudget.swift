import Foundation

/// How many Live Activities the app keeps open and scheduled, so that iOS
/// never refuses a new one ("Maximum number of activities for target
/// already exist"). iOS gives no API to read its limit: the app learns it
/// when a request fails (`targetMaximumExceeded`) or from the measurement in
/// Diagnostics, and stays at least one below it.
public enum LiveActivityBudget {
    /// The limit until one is measured on the phone (a cautious guess).
    public static let assumedLimit = 5
    /// Most routine changes scheduled ahead.
    public static let dayChangesMax = 2

    public static func limit(measured: Int?) -> Int {
        guard let measured, measured > 0 else { return assumedLimit }
        return measured
    }

    /// Open + scheduled activities allowed: one below the limit.
    public static func total(limit: Int) -> Int { max(1, limit - 1) }

    /// One Live Activity as the planner sees it.
    public struct Item: Hashable, Sendable {
        public enum Kind: Hashable, Sendable { case main, successor, day }
        public enum State: Hashable, Sendable { case pending, active, ended }
        public var id: String
        public var kind: Kind
        public var state: State
        /// When it started (or will start).
        public var start: Date

        public init(id: String, kind: Kind, state: State, start: Date) {
            self.id = id
            self.kind = kind
            self.state = state
            self.start = start
        }
    }

    /// At every wake of the app: what to end. Ended ones; of the live ones all
    /// but the newest; scheduled routine changes (planned again right after).
    /// With `keepScheduled` the routine changes stay (nothing is planned again).
    public static func tidy(_ items: [Item], keepScheduled: Bool = false) -> Set<String> {
        var out = Set(items.filter { $0.state == .ended }.map(\.id))
        let live = items.filter { $0.state == .active }
        if let newest = live.max(by: { $0.start < $1.start }) {
            out.formUnion(live.filter { $0.id != newest.id }.map(\.id))
        }
        if !keepScheduled { out.formUnion(items.filter { $0.state == .pending && $0.kind == .day }.map(\.id)) }
        return out
    }

    /// Before asking for a new activity now: everything else goes, except the
    /// newest live one (ended only once the new one is up).
    public static func beforeRequest(_ items: [Item]) -> Set<String> {
        var out = tidy(items)
        out.formUnion(items.filter { $0.state == .pending }.map(\.id))
        return out
    }

    /// How many routine changes may be scheduled, given what is left after
    /// tidying: every scheduled one becomes live by itself with the app
    /// closed, so all of them count.
    public static func dayChanges(_ items: [Item], limit: Int) -> Int {
        let open = items.filter { $0.state != .ended }.count
        return max(0, min(dayChangesMax, total(limit: limit) - open))
    }
}
