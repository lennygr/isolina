import Foundation
#if canImport(CoreGraphics)
import CoreGraphics // CGRect/CGPoint members on Apple platforms
#endif
import Testing
@testable import PetCore

@Suite("Island stroll")
struct IslandStrollTests {
    /// iPhone 17 Pro: 402 pt wide, island 376×110 px at 42 px from the top.
    static let island = CGRect(x: (402 - 376.0 / 3) / 2, y: 14, width: 376.0 / 3, height: 110.0 / 3)
    /// The island widened by another app's compact views (HIG: up to 62.33 pt each side).
    static let widened = island.insetBy(dx: -62.33, dy: 0)
    static let size: CGFloat = 128.0 / 3
    static let rig = Set(PetAnimationKind.allCases)
    static let nuvola: Set<PetAnimationKind> = [.idle, .blink, .sleep, .love, .happy]

    static func stroll(seed: UInt64, calm: Bool, kinds: Set<PetAnimationKind> = rig) -> IslandStroll {
        IslandStroll(island: island, size: size, kinds: kinds, seed: seed, calm: calm)
    }

    static func samples(_ stroll: IslandStroll, from start: Double = 0, minutes: Double = 10) -> [IslandStroll.Pose] {
        stride(from: start, to: start + minutes * 60, by: 0.05).map { stroll.pose(at: $0) }
    }

    enum Place { case left, below, right }

    /// Beside the island (clear of a widened island) or below it.
    static func place(_ pose: IslandStroll.Pose) -> Place? {
        guard pose.visible else { return nil }
        if pose.center.y > island.maxY { return .below }
        if pose.center.x > widened.maxX { return .right }
        if pose.center.x < widened.minX { return .left }
        return nil
    }

    /// Where the pet goes between two times, in order.
    static func route(_ stroll: IslandStroll, from start: Double, to end: Double) -> [Place] {
        var route: [Place] = []
        for t in stride(from: start, to: end, by: 0.05) {
            if let place = place(stroll.pose(at: t)), place != route.last { route.append(place) }
        }
        return route
    }

    @Test func sameSeedSameStroll() {
        let a = Self.stroll(seed: 7, calm: false)
        let b = Self.stroll(seed: 7, calm: false)
        let c = Self.stroll(seed: 8, calm: false)
        let times = stride(from: 0.0, to: 120, by: 0.37)
        #expect(times.allSatisfy { a.pose(at: $0) == b.pose(at: $0) })
        #expect(!times.allSatisfy { a.pose(at: $0) == c.pose(at: $0) })
    }

    /// Walking and doing things, the pet stays clear of the island and on screen.
    @Test(arguments: [UInt64(1), 2, 3, 42, 2026], [false, true])
    func staysOutOfTheIslandAndOnScreen(seed: UInt64, calm: Bool) {
        for pose in Self.samples(Self.stroll(seed: seed, calm: calm)) {
            let sprite = CGRect(x: pose.center.x - Self.size / 2, y: pose.center.y - Self.size / 2,
                                width: Self.size, height: Self.size)
            switch pose.phase {
            case .walking, .acting:
                // Napping, the pet leans on the island's edge (one point).
                #expect(!sprite.insetBy(dx: 0, dy: 1.5).intersects(Self.island), "\(pose)")
                #expect(sprite.minX >= 0 && sprite.maxX <= 402 && sprite.minY >= 0, "\(pose)")
                // Next to the island, clear of another app's compact views too.
                if pose.center.y <= Self.island.maxY {
                    #expect(!sprite.intersects(Self.widened), "\(pose)")
                }
            case .peeking:
                #expect(pose.upsideDown && sprite.maxY <= Self.island.maxY + Self.size * 0.55)
            case .hidden, .emerging, .entering:
                break
            }
        }
    }

    /// Within 30 seconds the pet goes all around the island: out, up the right
    /// side, under it, up the left side. The next outing goes the other way.
    @Test(arguments: [UInt64(1), 2, 3, 42, 2026], [false, true])
    func goesAllAroundWithin30Seconds(seed: UInt64, calm: Bool) {
        let stroll = Self.stroll(seed: seed, calm: calm)
        #expect(Self.route(stroll, from: 0, to: 30).starts(with: [.below, .right, .below, .left]))
        let first = stroll.tour(0).duration
        #expect(Self.route(stroll, from: first, to: first + stroll.tour(1).duration)
            == [.below, .left, .below, .right, .below])
    }

    /// Moving at least 60% of the time; short stops (2–4 s).
    @Test(arguments: [false, true])
    func walksMostOfTheTime(calm: Bool) {
        for seed in [UInt64(1), 42, 2026] {
            let stroll = Self.stroll(seed: seed, calm: calm)
            let poses = Self.samples(stroll)
            let moving = poses.filter { [.walking, .emerging, .entering].contains($0.phase) }.count
            #expect(Double(moving) / Double(poses.count) >= 0.6, "seed \(seed): \(moving) of \(poses.count)")
            for segment in (0..<IslandStroll.tours).flatMap({ stroll.tour($0).segments }) {
                switch segment.move {
                case .act, .peek: #expect((2...4).contains(segment.duration))
                case .hidden: #expect(segment.duration <= 2)
                case .walk, .jump, .rest: break
                }
            }
        }
    }

    /// Every act, on both sides and underneath.
    @Test(arguments: [false, true])
    func doesEverythingAllAround(calm: Bool) {
        let poses = Self.samples(Self.stroll(seed: 99, calm: calm), minutes: 15)
        var acts = Set<IslandStroll.Act>()
        var places: [Place: Int] = [:]
        for pose in poses {
            if case .acting(let act) = pose.phase {
                acts.insert(act)
                if let place = Self.place(pose) { places[place, default: 0] += 1 }
            }
        }
        let expected = Set(IslandStroll.Act.allCases).subtracting(calm ? [.peek, .hop] : [.peek])
        #expect(acts == expected)
        #expect(poses.contains { $0.phase == .peeking })
        #expect(poses.contains { $0.phase == .walking && $0.kind == .run })
        let total = places.values.reduce(0, +)
        for place in [Place.left, .below, .right] {
            #expect(Double(places[place] ?? 0) > Double(total) * 0.2, "\(place): \(places)")
        }
    }

    /// Reduce Motion: no jumps or bounces, a slower walk.
    @Test func calmWalkHasNoJumps() {
        let calm = Self.stroll(seed: 42, calm: true)
        #expect(calm.speed < Self.stroll(seed: 42, calm: false).speed)
        for segment in (0..<IslandStroll.tours).flatMap({ calm.tour($0).segments }) {
            for u in stride(from: 0, through: segment.duration, by: 0.05) {
                let pose = calm.pose(segment, at: u)
                switch segment.move {
                case .walk(let points):
                    // Exactly on the path: along the line below the island, or straight up and down.
                    #expect(pose.center == calm.along(points, CGFloat(min(1, u / segment.duration))).0)
                    for (a, b) in zip(points, points.dropFirst()) {
                        #expect(a.x == b.x || (a.y == calm.belowY && b.y == calm.belowY))
                    }
                case .jump(let from, let to, _):
                    // Straight out of the island (or in): no jump.
                    #expect(from.x == to.x && pose.center.x == from.x)
                    #expect(pose.center.y > min(from.y, to.y) - 1e-6 && pose.center.y < max(from.y, to.y) + 1e-6)
                case .act(let act, let at, _):
                    #expect(act != .hop && pose.center == at)
                case .hidden, .peek, .rest:
                    break
                }
            }
        }
    }

    /// Nuvola has five animations: the others fall back to hers.
    @Test(arguments: [false, true])
    func usesOnlyThePetAnimations(calm: Bool) {
        let stroll = Self.stroll(seed: 5, calm: calm, kinds: Self.nuvola)
        #expect(Self.samples(stroll).allSatisfy { Self.nuvola.contains($0.kind) })
    }

    @Test func estimatedIslandMatchesTheMeasuredOnes() throws {
        let pro = try #require(IslandStroll.estimatedIsland(windowWidth: 402, safeTop: 62, nativeScale: 3))
        #expect(abs(pro.minY - 14) < 0.01 && abs(pro.width - 376.0 / 3) < 0.01 && abs(pro.midX - 201) < 0.01)
        let base = try #require(IslandStroll.estimatedIsland(windowWidth: 393, safeTop: 59, nativeScale: 3))
        #expect(abs(base.minY - 34.0 / 3) < 0.5)
        #expect(IslandStroll.estimatedIsland(windowWidth: 390, safeTop: 47, nativeScale: 3) == nil)
    }
}
