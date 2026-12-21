import Foundation
import Testing
@testable import PetCore

/// A whole day of the app (routine, Focus on and off, headphones, arriving
/// home, background wakes, openings) as the controller handles it: the
/// activities open and scheduled never pass the budget, and after each wake
/// only one pet is in the island.
@Suite("Live Activity budget")
struct LiveActivityBudgetTests {
    typealias Item = LiveActivityBudget.Item

    /// What iOS holds, with the rules the app follows.
    struct Phone {
        var items: [Item] = []
        var next = 0
        let limit: Int
        var refused = 0
        var peak = 0

        mutating func newID() -> String {
            next += 1
            return "a\(next)"
        }

        /// iOS: requests past the limit fail.
        mutating func request(_ kind: Item.Kind, state: Item.State, start: Date) -> Bool {
            guard openCount < limit else {
                refused += 1
                return false
            }
            items.append(Item(id: newID(), kind: kind, state: state, start: start))
            peak = max(peak, openCount)
            return true
        }

        var openCount: Int { items.filter { $0.state != .ended }.count }
        var live: [Item] { items.filter { $0.state == .active } }

        mutating func end(_ ids: Set<String>) {
            for i in items.indices where ids.contains(items[i].id) { items[i].state = .ended }
            items.removeAll { $0.state == .ended }
        }

        /// Time passes with the app closed: scheduled ones start by themselves.
        mutating func advance(to now: Date) {
            for i in items.indices where items[i].state == .pending && items[i].start <= now {
                items[i].state = .active
            }
            peak = max(peak, openCount)
        }

        /// `scheduleDay()`: the next routine changes, within the budget.
        mutating func scheduleDay(now: Date) {
            let n = LiveActivityBudget.dayChanges(items, limit: limit)
            for k in 0..<n { _ = request(.day, state: .pending, start: now.addingTimeInterval(Double(k + 1) * 5400)) }
        }

        /// Any wake (Focus, place, reactions, BGAppRefresh): tidy, update the
        /// current one (no new activity), schedule again.
        mutating func wake(now: Date) {
            advance(to: now)
            end(LiveActivityBudget.tidy(items))
            scheduleDay(now: now)
        }

        /// The app opened: tidy, and a fresh activity when there is none.
        mutating func open(now: Date, fresh: Bool) {
            advance(to: now)
            end(LiveActivityBudget.tidy(items))
            guard live.isEmpty || fresh else { return scheduleDay(now: now) }
            let old = Set(live.map(\.id))
            end(LiveActivityBudget.beforeRequest(items))
            if request(.main, state: .active, start: now) {
                end(old)
                _ = request(.successor, state: .pending, start: now.addingTimeInterval(8 * 3600))
            }
            scheduleDay(now: now)
        }
    }

    static let start = Date(timeIntervalSince1970: 1_797_000_000)

    func day(limit: Int) -> Phone {
        var phone = Phone(limit: limit)
        func at(_ h: Double) -> Date { Self.start.addingTimeInterval(h * 3600) }
        phone.open(now: at(0), fresh: true)
        // Sleep Focus on and off several times, headphones, home, background refreshes.
        let wakes: [Double] = [0.5, 0.6, 0.7, 1, 1.2, 2, 3, 3.5, 4, 5, 6, 7, 7.5, 8, 9, 10, 11, 12, 13, 14, 15, 16]
        var opens: Set<Double> = [4, 9, 13]
        for (i, h) in wakes.enumerated() {
            // App closed in between: scheduled activities start by themselves.
            for m in stride(from: (i == 0 ? 0 : wakes[i - 1]), to: h, by: 0.05) {
                phone.advance(to: at(m))
                #expect(phone.openCount <= LiveActivityBudget.total(limit: limit), "at \(m) h")
            }
            if opens.remove(h) != nil {
                phone.open(now: at(h), fresh: h == 9)
            } else {
                phone.wake(now: at(h))
            }
            #expect(phone.live.count <= 1, "one pet in the island after the wake at \(h) h")
            #expect(phone.openCount <= LiveActivityBudget.total(limit: limit))
        }
        return phone
    }

    @Test(arguments: [3, 4, 5, 8])
    func wholeDayStaysInBudget(limit: Int) {
        let phone = day(limit: limit)
        #expect(phone.refused == 0)
        #expect(phone.peak <= LiveActivityBudget.total(limit: limit))
    }

    @Test func tidyKeepsNewestAndSuccessor() {
        let t = Self.start
        let items = [Item(id: "old", kind: .main, state: .active, start: t),
                     Item(id: "day1", kind: .day, state: .active, start: t.addingTimeInterval(60)),
                     Item(id: "day2", kind: .day, state: .pending, start: t.addingTimeInterval(7200)),
                     Item(id: "back", kind: .successor, state: .pending, start: t.addingTimeInterval(28_800)),
                     Item(id: "gone", kind: .main, state: .ended, start: t)]
        #expect(LiveActivityBudget.tidy(items) == ["old", "day2", "gone"])
        #expect(LiveActivityBudget.tidy(items, keepScheduled: true) == ["old", "gone"])
        #expect(LiveActivityBudget.beforeRequest(items) == ["old", "day2", "gone", "back"])
        let left = items.filter { !LiveActivityBudget.tidy(items).contains($0.id) }
        #expect(LiveActivityBudget.dayChanges(left, limit: 5) == 2)
        #expect(LiveActivityBudget.dayChanges(left, limit: 3) == 0)
        #expect(LiveActivityBudget.limit(measured: nil) == LiveActivityBudget.assumedLimit)
    }
}
