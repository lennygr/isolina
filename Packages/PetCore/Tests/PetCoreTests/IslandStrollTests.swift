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
    static let size: CGFloat = 128.0 / 3
    static let rig = Set(PetAnimationKind.allCases)
    static let nuvola: Set<PetAnimationKind> = [.idle, .blink, .sleep, .love, .happy]

    static func samples(_ stroll: IslandStroll, minutes: Double = 10) -> [IslandStroll.Pose] {
        stride(from: 0.0, to: minutes * 60, by: 0.05).map { stroll.pose(at: $0) }
    }

    @Test func sameSeedSameStroll() {
        let a = IslandStroll(island: Self.island, size: Self.size, kinds: Self.rig, seed: 7)
        let b = IslandStroll(island: Self.island, size: Self.size, kinds: Self.rig, seed: 7)
        let c = IslandStroll(island: Self.island, size: Self.size, kinds: Self.rig, seed: 8)
        let times = stride(from: 0.0, to: 120, by: 0.37)
        #expect(times.allSatisfy { a.pose(at: $0) == b.pose(at: $0) })
        #expect(!times.allSatisfy { a.pose(at: $0) == c.pose(at: $0) })
    }

    /// Walking and doing things, the pet stays clear of the island and on screen.
    @Test(arguments: [UInt64(1), 2, 3, 42, 2026])
    func staysOutOfTheIslandAndOnScreen(seed: UInt64) {
        let stroll = IslandStroll(island: Self.island, size: Self.size, kinds: Self.rig, seed: seed)
        for pose in Self.samples(stroll) {
            let sprite = CGRect(x: pose.center.x - Self.size / 2, y: pose.center.y - Self.size / 2,
                                width: Self.size, height: Self.size)
            switch pose.phase {
            case .walking, .acting:
                // Napping, the pet leans on the island's edge (one point).
                #expect(!sprite.insetBy(dx: 0, dy: 1.5).intersects(Self.island), "\(pose)")
                #expect(sprite.minX >= 0 && sprite.maxX <= 402 && sprite.minY >= 0, "\(pose)")
                // Next to the island, clear of another app's compact views too (HIG: 62.33 pt).
                if pose.center.y <= Self.island.maxY {
                    #expect(!sprite.intersects(Self.island.insetBy(dx: -62.33, dy: 0)), "\(pose)")
                }
            case .peeking:
                #expect(pose.upsideDown && sprite.maxY <= Self.island.maxY + Self.size * 0.55)
            case .hidden, .emerging, .entering:
                break
            }
        }
    }

    @Test func doesEverythingAndMostlyBelow() {
        let stroll = IslandStroll(island: Self.island, size: Self.size, kinds: Self.rig, seed: 99)
        let poses = Self.samples(stroll, minutes: 15)
        var acts = Set<IslandStroll.Act>()
        var below = 0, beside = 0
        for pose in poses {
            if case .acting(let act) = pose.phase {
                acts.insert(act)
                if pose.center.y > Self.island.maxY { below += 1 } else { beside += 1 }
            }
        }
        #expect(acts == Set(IslandStroll.Act.allCases).subtracting([.peek]))
        #expect(poses.contains { $0.phase == .peeking })
        #expect(poses.contains { $0.phase == .walking && $0.kind == .run })
        #expect(below > beside * 2)
    }

    /// Nuvola has five animations: the others fall back to hers.
    @Test func usesOnlyThePetAnimations() {
        let stroll = IslandStroll(island: Self.island, size: Self.size, kinds: Self.nuvola, seed: 5)
        #expect(Self.samples(stroll).allSatisfy { Self.nuvola.contains($0.kind) })
        #expect(stroll.restingPose.kind == .idle && stroll.restingPose.visible)
        #expect(stroll.restingPose.center.y > Self.island.maxY)
    }

    @Test func estimatedIslandMatchesTheMeasuredOnes() throws {
        let pro = try #require(IslandStroll.estimatedIsland(windowWidth: 402, safeTop: 62, nativeScale: 3))
        #expect(abs(pro.minY - 14) < 0.01 && abs(pro.width - 376.0 / 3) < 0.01 && abs(pro.midX - 201) < 0.01)
        let base = try #require(IslandStroll.estimatedIsland(windowWidth: 393, safeTop: 59, nativeScale: 3))
        #expect(abs(base.minY - 34.0 / 3) < 0.5)
        #expect(IslandStroll.estimatedIsland(windowWidth: 390, safeTop: 47, nativeScale: 3) == nil)
    }
}
