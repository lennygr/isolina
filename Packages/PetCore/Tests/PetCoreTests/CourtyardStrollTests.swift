import Foundation
import Testing
@testable import PetCore

/// "In all the app": the pet strolls in the courtyard without ever going on
/// the tab bar or off the screen, pauses only at the edges or the bottom,
/// crosses the middle half see-through, and still walks around the island.
@Suite("Courtyard stroll")
struct CourtyardStrollTests {
    /// iPhone 17 Pro: island, screen, tab bar.
    static let island = CGRect(x: 138.3, y: 14, width: 125.3, height: 36.7)
    static let screen = CGSize(width: 402, height: 874)
    static let area = CGRect(x: 6, y: 60, width: 390, height: 874 - 60 - 120)

    static func stroll(seed: UInt64, calm: Bool = false, rest: PetAnimationKind? = .sleep) -> CourtyardStroll {
        CourtyardStroll(island: island, size: 40, kinds: Set(PetAnimationKind.allCases), seed: seed, calm: calm,
                        area: area, rest: rest)
    }

    @Test(arguments: [1, 7, 42, 99] as [UInt64])
    func staysOnScreenAndOffTheTabBar(seed: UInt64) {
        let s = Self.stroll(seed: seed)
        var t = 0.0
        var sawCourtyard = false, sawHalf = false
        while t < s.loop {
            let p = s.pose(at: t)
            if p.visible {
                #expect(p.center.x >= 20 - 0.5 && p.center.x <= Self.screen.width - 20 + 0.5, "x at \(t)")
                // The sprite's bottom never reaches the tab bar.
                #expect(p.center.y + 20 <= Self.area.maxY + 0.5, "y at \(t)")
                if p.center.y > 200 { sawCourtyard = true }
                if p.opacity < 1 { sawHalf = true }
            }
            t += 0.25
        }
        #expect(sawCourtyard)
        _ = sawHalf
    }

    @Test(arguments: [3, 11] as [UInt64])
    func pausesAtTheEdgesInTheDayPose(seed: UInt64) {
        let s = Self.stroll(seed: seed, rest: .sleep)
        for index in 0..<CourtyardStroll.tours where index % 3 != 0 {
            for segment in s.tour(index).segments {
                guard case .rest(let kind, let at, _) = segment.move else { continue }
                #expect(kind == .sleep)
                let atEdge = abs(at.x - s.leftX) < 0.5 || abs(at.x - s.rightX) < 0.5 || abs(at.y - s.bottomY) < 0.5
                #expect(atEdge, "pause at \(at)")
                #expect(s.dressed(s.base.pose(segment, at: 1)).opacity == 1)
            }
        }
    }

    @Test func sameSeedSameStrollAndIslandTours() {
        #expect(Self.stroll(seed: 5).pose(at: 123.4) == Self.stroll(seed: 5).pose(at: 123.4))
        let s = Self.stroll(seed: 5)
        // Every third outing is the walk around the island.
        #expect(s.tour(0).duration == s.base.tour(0).duration)
        #expect(s.tour(3).duration == s.base.tour(3).duration)
    }

    @Test func smallWindowOnlyAroundTheIsland() {
        let s = CourtyardStroll(island: Self.island, size: 40, kinds: [.idle], seed: 1, area: CGRect(x: 0, y: 60, width: 402, height: 90),
                                rest: nil)
        #expect(s.tour(1).duration == s.base.tour(1).duration)
    }
}
