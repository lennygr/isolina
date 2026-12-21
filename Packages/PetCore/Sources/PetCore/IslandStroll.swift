import Foundation
#if canImport(CoreGraphics)
import CoreGraphics // CGRect/CGPoint members on Apple platforms
#endif

/// The wandering pet (app open): it comes out of the Dynamic Island and walks
/// all around it, from one side of the island, under it, to the other side
/// (the next outing the other way round), stopping briefly on each side and
/// underneath to do something (look at it, dance, nap, wave, eat, jump; or
/// peek from under its edge before coming out). It walks most of the time.
/// A pure function of time and seed: the app draws it, the tests check it.
///
/// `calm` (Reduce Motion): the same walk, slower, without jumps or bounces.
///
/// The spots beside the island stay clear of another app's compact views,
/// which widen the island. The app masks out the island (and the screen
/// above it), so the pet disappears inside it.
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
        /// Less than 1 crossing the middle of the screen (the courtyard).
        public var opacity: Double = 1
    }

    /// The island, in window points.
    public let island: CGRect
    /// Side of the sprite, in points.
    public let size: CGFloat
    /// Animations the pet has (the others fall back to similar ones).
    public let kinds: Set<PetAnimationKind>
    public let seed: UInt64
    /// Reduce Motion: slower, no jumps, no bounces.
    public let calm: Bool
    /// The first tours (ten minutes or more) repeat: each one starts and ends
    /// inside the island, so the loop is seamless and a pose costs little.
    public private(set) var loop: Double = 0
    static let tours = 20

    /// Gap between the island and the sprite: small below; at the sides wider
    /// than the compact views of another app's activity, which widen the
    /// island (HIG: up to 52.33 pt each side, 62.33 pt on 430 pt screens).
    static let belowGap: CGFloat = 3
    static let sideGap: CGFloat = 66
    /// Walking speed, points per second.
    var speed: CGFloat { calm ? 30 : 42 }

    public init(island: CGRect, size: CGFloat, kinds: Set<PetAnimationKind>, seed: UInt64, calm: Bool = false) {
        self.island = island
        self.size = size
        self.kinds = kinds
        self.seed = seed
        self.calm = calm
        loop = (0..<Self.tours).reduce(0) { $0 + tour($1).duration }
    }

    // MARK: - Geometry

    public var belowY: CGFloat { island.maxY + Self.belowGap + size / 2 }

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

    /// One outing: out of the island, all around it with three stops, back in.
    struct Segment: Sendable {
        enum Move: Sendable {
            case hidden
            case peek(x: CGFloat)
            case jump(from: CGPoint, to: CGPoint, out: Bool)
            case walk([CGPoint])
            case act(Act, at: CGPoint, facingLeft: Bool)
            /// A pause in the courtyard, in a pose of its own (the day's activity).
            case rest(PetAnimationKind, at: CGPoint, facingLeft: Bool)
        }

        var duration: Double
        var move: Move
    }

    struct Tour: Sendable {
        var segments: [Segment]
        var duration: Double { segments.reduce(0) { $0 + $1.duration } }
    }

    /// Out of the island, to one side, under the island, up the other side,
    /// back under it and in: the first outing goes right first, the next ones
    /// alternate. The first outing is quick: all around in under 30 seconds.
    func tour(_ index: Int) -> Tour {
        var rng = SplitMix64(seed: seed &+ UInt64(index) &* 0x9E37_79B9_7F4A_7C15)
        let first = index == 0
        let rightFirst = index % 2 == 0
        var segments: [Segment] = []
        segments.append(Segment(duration: first ? 0.5 : rng.double(in: 1.0...1.8), move: .hidden))
        if !first && rng.double(in: 0...1) < 0.3 {
            segments.append(Segment(duration: calm ? 2.8 : 2.4, move: .peek(x: below(rng.double(in: 0.25...0.75)).x)))
        }
        var here = below(rng.double(in: 0.3...0.7))
        segments.append(Segment(duration: calm ? 1.6 : 0.8, move: .jump(from: inside(here.x), to: here, out: true)))
        var last: Act?
        for stop in [side(right: rightFirst), below(rng.double(in: 0.15...0.85)), side(right: !rightFirst)] {
            let act = Act.allCases
                .filter { $0 != .peek && $0 != last && !(calm && $0 == .hop) && !(first && $0 == .nap) }
                .randomElement(using: &rng) ?? .look
            last = act
            var spot = stop
            if stop.y == belowY {
                // Napping, the pet leans on the island; hopping, it stays clear of it.
                if act == .nap { spot.y -= 3 }
                if act == .hop { spot.y += 5 }
            }
            segments.append(walk(from: here, to: spot))
            here = spot
            let facingLeft = act == .wave ? false : spot.x > island.midX
            // Short stops (2–4 s), shortest on the first outing.
            let pause = first ? 2 : act == .nap ? rng.double(in: 3...3.6) : rng.double(in: 2...3)
            segments.append(Segment(duration: pause, move: .act(act, at: spot, facingLeft: facingLeft)))
        }
        let exit = below(rng.double(in: 0.2...0.8))
        segments.append(walk(from: here, to: exit))
        segments.append(Segment(duration: calm ? 1.6 : 0.7, move: .jump(from: exit, to: inside(exit.x), out: false)))
        return Tour(segments: segments)
    }

    /// Walks along the line below the island; spots at the sides are reached
    /// from the corner below them.
    func walk(from a: CGPoint, to b: CGPoint) -> Segment {
        var points = [a]
        if a.y < belowY - 1 { points.append(CGPoint(x: a.x, y: belowY)) }
        if b.y < belowY - 1 { points.append(CGPoint(x: b.x, y: belowY)) }
        points.append(b)
        let length = zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        return Segment(duration: max(0.6, Double(length / speed)), move: .walk(points))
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
            // Down, hold, back up (slower when calm).
            let ramp = calm ? 0.9 : 0.5
            let out = min(1, u / ramp, (segment.duration - u) / ramp)
            var p = inside(x)
            p.y += size * 0.55 * CGFloat(ease(max(0, out)))
            return Pose(center: p, kind: kind(for: .peek), clipTime: u, facingLeft: false, upsideDown: true,
                        phase: .peeking)
        case .jump(let from, let to, let out):
            var p = mix(from, to, ease(k))
            // Calm: it slides out of (into) the island, no jump.
            if !calm { p.y -= CGFloat(sin(k * .pi)) * 8 }
            return Pose(center: p, kind: kind(.happy, .run), clipTime: u, facingLeft: to.x < from.x,
                        upsideDown: false, phase: out ? .emerging : .entering)
        case .walk(let points):
            let (p, dx) = along(points, CGFloat(k))
            var q = p
            // Little hops, none at the ends (no bump into the island when
            // arriving), none when calm.
            if !calm { q.y -= CGFloat(abs(sin(u * .pi * 2)) * min(1, 4 * k, 4 * (1 - k))) * 2.5 }
            return Pose(center: q, kind: kind(.run, .happy), clipTime: u, facingLeft: dx < 0, upsideDown: false,
                        phase: .walking)
        case .rest(let wanted, let at, let facingLeft):
            return Pose(center: at, kind: kinds.contains(wanted) ? wanted : kind(.idle), clipTime: u,
                        facingLeft: facingLeft, upsideDown: false, phase: .acting(.look))
        case .act(let act, let at, let facingLeft):
            var p = at
            if act == .hop && !calm { p.y -= CGFloat(abs(sin(u * .pi * 2))) * 8 }
            return Pose(center: p, kind: kind(for: act), clipTime: u, facingLeft: facingLeft, upsideDown: false,
                        phase: .acting(act))
        }
    }

    /// The point at fraction `k` of a polyline, and the horizontal direction
    /// there: going up or down at a side, the pet faces where it is heading.
    func along(_ points: [CGPoint], _ k: CGFloat) -> (CGPoint, CGFloat) {
        let pairs = Array(zip(points, points.dropFirst()))
        let total = pairs.reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        guard total > 0, let end = points.last else { return (points.first ?? .zero, 0) }
        let heading = end.x - points[0].x
        var left = k * total
        for (a, b) in pairs {
            let length = hypot(b.x - a.x, b.y - a.y)
            if left <= length {
                let dx = abs(b.x - a.x) > 0.5 ? b.x - a.x : heading
                return (length > 0 ? mix(a, b, Double(left / length)) : b, dx)
            }
            left -= length
        }
        return (end, heading)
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
