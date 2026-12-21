import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// "In all the app": the wandering pet now and then comes down from the
/// island and strolls around the screen, as in a courtyard. It keeps to the
/// edges and the bottom margin, pauses there doing the day's activity, seldom
/// crosses the middle (quickly, half see-through over the content) and goes
/// back into the island. Every third outing is the usual walk around the
/// island. Never on the tab bar: `area` ends above it. A pure function of time
/// and seed, like `IslandStroll`.
public struct CourtyardStroll: Sendable {
    public let base: IslandStroll
    /// Where the sprite's centre may go (window points): under the island,
    /// inside the screen's margins, above the tab bar.
    public let area: CGRect
    /// The pose for the pauses (the day's activity), nil: one of the usual acts.
    public let rest: PetAnimationKind?
    public private(set) var loop: Double = 0
    static let tours = 12
    /// Width of the bands along the edges where the pet is fully visible.
    public var band: CGFloat { base.size * 0.9 }

    public init(island: CGRect, size: CGFloat, kinds: Set<PetAnimationKind>, seed: UInt64, calm: Bool = false,
                area: CGRect, rest: PetAnimationKind?) {
        base = IslandStroll(island: island, size: size, kinds: kinds, seed: seed, calm: calm)
        let half = size / 2
        // The centre stays half a sprite inside the area.
        self.area = area.insetBy(dx: half, dy: half)
        self.rest = rest
        loop = (0..<Self.tours).reduce(0) { $0 + tour($1).duration }
    }

    var leftX: CGFloat { area.minX }
    var rightX: CGFloat { area.maxX }
    var bottomY: CGFloat { area.maxY }
    var topY: CGFloat { max(area.minY, base.belowY) }

    func tour(_ index: Int) -> IslandStroll.Tour {
        // Too little room (landscape, small window): only around the island.
        if index % 3 == 0 || area.height < base.size * 3 || area.width < base.size * 3 { return base.tour(index) }
        var rng = SplitMix64(seed: base.seed &+ 0xC0FF_EE00 &+ UInt64(index) &* 0x9E37_79B9_7F4A_7C15)
        var segments: [IslandStroll.Segment] = []
        segments.append(.init(duration: rng.double(in: 1.0...2.0), move: .hidden))
        let outX = base.below(rng.double(in: 0.3...0.7)).x
        var here = CGPoint(x: outX, y: base.belowY)
        segments.append(.init(duration: base.calm ? 1.6 : 0.8, move: .jump(from: base.inside(outX), to: here, out: true)))
        // Down one side.
        var onRight = rng.double(in: 0...1) < 0.5
        let corner = CGPoint(x: onRight ? rightX : leftX, y: topY)
        segments.append(walk([here, corner]))
        here = corner
        let stops = Int(rng.double(in: 3...4.99))
        for _ in 0..<stops {
            let r = rng.double(in: 0...1)
            var target: CGPoint
            var path: [CGPoint]
            var fast = false
            if r < 0.6 {
                // Along the nearest edge (from the bottom margin: there first).
                let edgeX = here.x - leftX < rightX - here.x ? leftX : rightX
                target = CGPoint(x: edgeX, y: CGFloat(rng.double(in: Double(topY)...Double(bottomY))))
                path = [here, CGPoint(x: edgeX, y: here.y), target]
            } else if r < 0.88 {
                // Along the bottom margin.
                target = CGPoint(x: CGFloat(rng.double(in: Double(leftX)...Double(rightX))), y: bottomY)
                path = [here, CGPoint(x: here.x, y: bottomY), target]
            } else {
                // Across, quickly.
                onRight.toggle()
                target = CGPoint(x: onRight ? rightX : leftX, y: here.y)
                path = [here, target]
                fast = true
            }
            if target.y < bottomY - 0.5 && abs(target.x - leftX) > 0.5 && abs(target.x - rightX) > 0.5 {
                // Never a pause in the middle: back to the nearest edge.
                target.x = target.x - leftX < rightX - target.x ? leftX : rightX
                path.append(target)
            }
            onRight = abs(target.x - rightX) < abs(target.x - leftX)
            segments.append(walk(path, fast: fast))
            here = target
            let pose = rest ?? base.kind(for: ([.look, .dance, .nap, .snack] as [IslandStroll.Act]).randomElement(using: &rng) ?? .look)
            segments.append(.init(duration: rng.double(in: 3...6),
                                  move: .rest(pose, at: here, facingLeft: here.x > (leftX + rightX) / 2)))
        }
        // Back up the nearest edge and into the island.
        let edgeX = here.x - leftX < rightX - here.x ? leftX : rightX
        let back = CGPoint(x: base.below(rng.double(in: 0.2...0.8)).x, y: base.belowY)
        segments.append(walk([here, CGPoint(x: edgeX, y: here.y), CGPoint(x: edgeX, y: topY), back]))
        segments.append(.init(duration: base.calm ? 1.6 : 0.7, move: .jump(from: back, to: base.inside(back.x), out: false)))
        return IslandStroll.Tour(segments: segments)
    }

    func walk(_ points: [CGPoint], fast: Bool = false) -> IslandStroll.Segment {
        let length = zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        let speed = base.speed * (fast ? 2.4 : 1)
        return .init(duration: max(0.6, Double(length / speed)), move: .walk(points))
    }

    /// Where the pet is `time` seconds after the stroll started.
    public func pose(at time: Double) -> IslandStroll.Pose {
        let t = loop > 0 ? max(0, time).truncatingRemainder(dividingBy: loop) : 0
        var start = 0.0
        for index in 0..<Self.tours {
            let tour = self.tour(index)
            guard t < start + tour.duration || index == Self.tours - 1 else {
                start += tour.duration
                continue
            }
            var segStart = start
            for segment in tour.segments {
                if t < segStart + segment.duration { return dressed(base.pose(segment, at: max(0, t - segStart))) }
                segStart += segment.duration
            }
            let last = tour.segments[tour.segments.count - 1]
            return dressed(base.pose(last, at: last.duration))
        }
        return base.pose(at: 0)
    }

    /// Half see-through away from the edges and the bottom margin (over the content).
    func dressed(_ pose: IslandStroll.Pose) -> IslandStroll.Pose {
        var p = pose
        let c = p.center
        let nearEdge = c.x - leftX < band || rightX - c.x < band || bottomY - c.y < band || c.y < base.belowY + band
        p.opacity = nearEdge ? 1 : 0.45
        return p
    }
}
