import Foundation
#if canImport(CoreGraphics)
import CoreGraphics // CGRect/CGPoint members on Apple platforms
#endif

/// The wandering pet (app open): it comes out of the Dynamic Island, walks
/// around it and does something next to it (looks at it, dances, naps, waves,
/// eats, peeks from under its edge, jumps), in a random order. A pure function
/// of time and seed: the app draws it, the tests check it.
///
/// Spots below the island come first: another app's activity can widen the
/// island sideways and cover a pet sitting next to it. The app masks out the
/// island (and the screen above it), so the pet disappears inside it.
public struct IslandStroll: Sendable {
    public enum Act: String, CaseIterable, Sendable {
        case look, dance, nap, wave, snack, peek, hop
    }

    public enum Phase: Equatable, Sendable {
        case hidden, emerging, walking, entering, peeking
        case acting(Act)
    }

    public struct Pose: Equatable, Sendable {
        public var center: CGPoint
        public var kind: PetAnimationKind
        /// Seconds into the clip.
        public var clipTime: Double
        public var facingLeft: Bool
        /// Hanging upside down from the island's bottom edge (peek).
        public var upsideDown: Bool
        public var phase: Phase
        public var visible: Bool { phase != .hidden }
    }

    /// The island, in window points.
    public let island: CGRect
    /// Side of the sprite, in points.
    public let size: CGFloat
    /// Animations the pet has (the others fall back to similar ones).
    public let kinds: Set<PetAnimationKind>
    public let seed: UInt64
    /// The first tours (about ten minutes) repeat: each one starts and ends
    /// inside the island, so the loop is seamless and a pose costs little.
    public private(set) var loop: Double = 0
    static let tours = 20

    /// Gap between the island and the sprite: small below; at the sides wider
    /// than the compact views of another app's activity, which widen the
    /// island (HIG: up to 52.33 pt each side, 62.33 pt on 430 pt screens).
    static let belowGap: CGFloat = 3
    static let sideGap: CGFloat = 66
    /// Walking speed, points per second.
    static let speed: CGFloat = 55

    public init(island: CGRect, size: CGFloat, kinds: Set<PetAnimationKind>, seed: UInt64) {
        self.island = island
        self.size = size
        self.kinds = kinds
        self.seed = seed
        loop = (0..<Self.tours).reduce(0) { $0 + tour($1).duration }
    }

    // MARK: - Geometry

    var belowY: CGFloat { island.maxY + Self.belowGap + size / 2 }

    /// Below the island: `f` = 0 at its left end, 1 at its right end.
    func below(_ f: Double) -> CGPoint {
        CGPoint(x: island.minX + size / 2 + CGFloat(f) * max(0, island.width - size), y: belowY)
    }

    /// Next to the island, with room for a widened island.
    func side(right: Bool) -> CGPoint {
        let dx = Self.sideGap + size / 2
        return CGPoint(x: right ? island.maxX + dx : island.minX - dx, y: island.midY + 2)
    }

    /// Inside the island (masked out), right above `x`.
    func inside(_ x: CGFloat) -> CGPoint {
        CGPoint(x: x, y: island.maxY - size / 2 - 2)
    }

    /// Sitting next to the island, still (Reduce Motion).
    public var restingPose: Pose {
        Pose(center: below(0.88), kind: kind(.idle), clipTime: 0, facingLeft: true, upsideDown: false,
             phase: .acting(.look))
    }

    /// The island when the model is not in the table. The measured islands are
    /// 376×110 px with their top 144 px above the bottom of the top safe area
    /// (iPhone 16: 59 pt, 17 Pro: 62 pt); a top inset of 50 pt or less means a
    /// notch or no cutout: no island.
    public static func estimatedIsland(windowWidth: CGFloat, safeTop: CGFloat, nativeScale: CGFloat) -> CGRect? {
        guard safeTop > 50, nativeScale > 0 else { return nil }
        let width = 376 / nativeScale, height = 110 / nativeScale
        let top = (safeTop * nativeScale - 144) / nativeScale
        return CGRect(x: (windowWidth - width) / 2, y: top, width: width, height: height)
    }

    // MARK: - Animations

    /// The first of `wanted` the pet has, else idle.
    func kind(_ wanted: PetAnimationKind...) -> PetAnimationKind {
        wanted.first(where: kinds.contains) ?? .idle
    }

    func kind(for act: Act) -> PetAnimationKind {
        switch act {
        case .look: kind(.idle)
        case .dance: kind(.dance, .happy)
        case .nap: kind(.sleep, .idle)
        case .wave: kind(.wave, .happy, .love)
        case .snack: kind(.eat, .love, .happy)
        case .peek: kind(.wave, .blink, .idle)
        case .hop: kind(.happy, .dance)
        }
    }

    // MARK: - Tours

    /// One outing: out of the island, a few things to do, back in.
    struct Segment: Sendable {
        enum Move: Sendable {
            case hidden
            case peek(x: CGFloat)
            case jump(from: CGPoint, to: CGPoint, out: Bool)
            case walk([CGPoint])
            case act(Act, at: CGPoint, facingLeft: Bool)
        }

        var duration: Double
        var move: Move
    }

    struct Tour: Sendable {
        var segments: [Segment]
        var duration: Double { segments.reduce(0) { $0 + $1.duration } }
    }

    func tour(_ index: Int) -> Tour {
        var rng = SplitMix64(seed: seed &+ UInt64(index) &* 0x9E37_79B9_7F4A_7C15)
        var segments: [Segment] = []
        segments.append(Segment(duration: index == 0 ? 0.6 : rng.double(in: 1.5...3.5), move: .hidden))
        if rng.double(in: 0...1) < 0.4 {
            segments.append(Segment(duration: 2.8, move: .peek(x: below(rng.double(in: 0.25...0.75)).x)))
        }
        var here = below(rng.double(in: 0.2...0.8))
        segments.append(Segment(duration: 0.8, move: .jump(from: inside(here.x), to: here, out: true)))
        var last: Act?
        let count = 3 + Int(rng.next() % 2)
        for i in 0..<count {
            var act = Act.allCases.filter { $0 != .peek && $0 != last }.randomElement(using: &rng) ?? .look
            if i == 0 && act == .nap { act = .look }
            last = act
            let spot = self.spot(for: act, rng: &rng)
            if i > 0 || spot != here {
                segments.append(walk(from: here, to: spot))
            }
            here = spot
            let facingLeft = act == .wave ? false : spot.x > island.midX
            segments.append(Segment(duration: duration(of: act, rng: &rng),
                                    move: .act(act, at: spot, facingLeft: facingLeft)))
        }
        let exit = below(rng.double(in: 0.2...0.8))
        segments.append(walk(from: here, to: exit))
        segments.append(Segment(duration: 0.7, move: .jump(from: exit, to: inside(exit.x), out: false)))
        return Tour(segments: segments)
    }

    func spot(for act: Act, rng: inout SplitMix64) -> CGPoint {
        let besides = rng.double(in: 0...1) < 0.25
        switch act {
        case .look:
            if besides { return side(right: rng.next() % 2 == 0) }
            return below(rng.next() % 2 == 0 ? 0.04 : 0.96)
        case .wave, .snack:
            return besides ? side(right: rng.next() % 2 == 0) : below(rng.double(in: 0.1...0.9))
        case .nap:
            // Leaning on the island: tucked under its edge.
            var p = below(rng.double(in: 0.15...0.85))
            p.y -= 3
            return p
        case .hop:
            // A little lower: the jumps stay clear of the island.
            var p = below(rng.double(in: 0.25...0.75))
            p.y += 5
            return p
        case .dance, .peek:
            return below(rng.double(in: 0.25...0.75))
        }
    }

    func duration(of act: Act, rng: inout SplitMix64) -> Double {
        switch act {
        case .look: rng.double(in: 4...6)
        case .nap: rng.double(in: 5...7)
        case .dance, .snack: 4
        case .wave, .hop: 3
        case .peek: 2.8
        }
    }

    /// Walks along the line below the island; spots at the sides are reached
    /// from the corner below them.
    func walk(from a: CGPoint, to b: CGPoint) -> Segment {
        var points = [a]
        if a.y < belowY - 1 { points.append(CGPoint(x: a.x, y: belowY)) }
        if b.y < belowY - 1 { points.append(CGPoint(x: b.x, y: belowY)) }
        points.append(b)
        let length = zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        return Segment(duration: max(0.6, Double(length / Self.speed)), move: .walk(points))
    }

    // MARK: - Pose at a time

    /// Where the pet is `t` seconds after the stroll started.
    public func pose(at time: Double) -> Pose {
        let t = loop > 0 ? max(0, time).truncatingRemainder(dividingBy: loop) : 0
        var start = 0.0
        var index = 0
        while true {
            let tour = self.tour(index)
            if t < start + tour.duration || index >= Self.tours - 1 {
                var segStart = start
                for segment in tour.segments {
                    if t < segStart + segment.duration {
                        return pose(segment, at: max(0, t - segStart))
                    }
                    segStart += segment.duration
                }
                return pose(tour.segments[tour.segments.count - 1], at: tour.segments.last?.duration ?? 0)
            }
            start += tour.duration
            index += 1
        }
    }

    func pose(_ segment: Segment, at u: Double) -> Pose {
        let k = segment.duration > 0 ? min(1, u / segment.duration) : 1
        switch segment.move {
        case .hidden:
            return Pose(center: inside(island.midX), kind: kind(.idle), clipTime: u, facingLeft: false,
                        upsideDown: false, phase: .hidden)
        case .peek(let x):
            // Down in 0.5 s, hold, back up in the last 0.5 s.
            let out = min(1, u / 0.5, (segment.duration - u) / 0.5)
            var p = inside(x)
            p.y += size * 0.55 * CGFloat(ease(max(0, out)))
            return Pose(center: p, kind: kind(for: .peek), clipTime: u, facingLeft: false, upsideDown: true,
                        phase: .peeking)
        case .jump(let from, let to, let out):
            var p = mix(from, to, ease(k))
            p.y -= CGFloat(sin(k * .pi)) * 8
            return Pose(center: p, kind: kind(.happy, .run), clipTime: u, facingLeft: to.x < from.x,
                        upsideDown: false, phase: out ? .emerging : .entering)
        case .walk(let points):
            let (p, dx) = along(points, CGFloat(k))
            var q = p
            // Little hops, none at the ends (no bump into the island when arriving).
            q.y -= CGFloat(abs(sin(u * .pi * 2)) * min(1, 4 * k, 4 * (1 - k))) * 2.5
            return Pose(center: q, kind: kind(.run, .happy), clipTime: u, facingLeft: dx < 0, upsideDown: false,
                        phase: .walking)
        case .act(let act, let at, let facingLeft):
            var p = at
            if act == .hop { p.y -= CGFloat(abs(sin(u * .pi * 2))) * 8 }
            return Pose(center: p, kind: kind(for: act), clipTime: u, facingLeft: facingLeft, upsideDown: false,
                        phase: .acting(act))
        }
    }

    /// The point at fraction `k` of a polyline, and the horizontal direction there.
    func along(_ points: [CGPoint], _ k: CGFloat) -> (CGPoint, CGFloat) {
        let pairs = Array(zip(points, points.dropFirst()))
        let total = pairs.reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        guard total > 0, let first = pairs.first else { return (points.first ?? .zero, 0) }
        var left = k * total
        var dx = first.1.x - first.0.x
        for (a, b) in pairs {
            let length = hypot(b.x - a.x, b.y - a.y)
            if abs(b.x - a.x) > 0.5 { dx = b.x - a.x }
            if left <= length {
                return (length > 0 ? mix(a, b, Double(left / length)) : b, dx)
            }
            left -= length
        }
        return (points[points.count - 1], dx)
    }

    func mix(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * CGFloat(k), y: a.y + (b.y - a.y) * CGFloat(k))
    }

    func ease(_ k: Double) -> Double { k * k * (3 - 2 * k) }
}

/// Small, fast, seedable generator (SplitMix64): the same seed gives the same stroll.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func double(in range: ClosedRange<Double>) -> Double {
        range.lowerBound + Double(next() >> 11) / Double(1 << 53) * (range.upperBound - range.lowerBound)
    }
}
