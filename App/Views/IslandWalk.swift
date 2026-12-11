import PetCore
import PetCoreUI
import SwiftUI
import UIKit

/// Where the Dynamic Island is. iOS has no public API for it, so the island is
/// looked up by the screen's native width, which tells the iPhone families
/// apart (Apple simulator profiles: 1179 = 14 Pro, 15, 15 Pro, 16; 1206 = 16 Pro,
/// 17, 17 Pro, 18 Pro; 1260 = Air; 1290 = 14 Pro Max, 15 Plus, 15 Pro Max,
/// 16 Plus; 1320 = 16 Pro Max, 17 Pro Max, 18 Pro Max). Sizes are in native
/// pixels, measured on simulator screenshots in CI (Tools/ci/measure_island.py),
/// so Display Zoom is handled by dividing by the native scale.
struct IslandGeometry: Equatable {
    /// Island in points, in portrait window coordinates.
    var rect: CGRect

    struct Pixels: Equatable {
        var width: CGFloat
        var height: CGFloat
        var top: CGFloat
    }

    static let byNativeWidth: [Int: Pixels] = [
        1179: Pixels(width: 377, height: 112, top: 34),
        1206: Pixels(width: 377, height: 112, top: 42),
        1260: Pixels(width: 377, height: 112, top: 42),
        1290: Pixels(width: 377, height: 112, top: 34),
        1320: Pixels(width: 377, height: 112, top: 42),
    ]

    @MainActor static func current(windowWidth: CGFloat) -> IslandGeometry? {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return nil }
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen
        guard let screen else { return nil }
        let native = screen.nativeBounds.size
        guard let px = byNativeWidth[Int(min(native.width, native.height).rounded())] else { return nil }
        let scale = screen.nativeScale
        let size = CGSize(width: px.width / scale, height: px.height / scale)
        return IslandGeometry(rect: CGRect(x: (windowWidth - size.width) / 2, y: px.top / scale,
                                           width: size.width, height: size.height))
    }
}

/// "Walk mode": with the app open iOS hides our Live Activity, so the pet
/// comes out of the real Dynamic Island, sits next to it, walks under it to
/// the other side and hides again. 60 fps, purely decorative, no touches.
struct IslandWalkOverlay: View {
    let pet: PetDefinition
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var epoch = Date()

    var body: some View {
        GeometryReader { geo in
            if let island = IslandGeometry.current(windowWidth: geo.size.width),
               let art = BuiltInPets.artwork(id: pet.id) {
                let sit = SpriteImage.cgImages(art.clip(.idle).frames, palette: art.palette)
                let hop = SpriteImage.cgImages(art.clip(.happy).frames, palette: art.palette)
                if reduceMotion {
                    sprite(sit.first, flipped: false)
                        .position(WalkPath.seat(.right, island: island.rect))
                } else {
                    TimelineView(.animation) { context in
                        let pose = WalkPath.pose(at: context.date.timeIntervalSince(epoch), island: island.rect)
                        let frames = pose.hopping ? hop : sit
                        let index = frames.isEmpty ? 0 : Int(pose.frameClock * (pose.hopping ? 6 : 2)) % frames.count
                        sprite(frames.isEmpty ? nil : frames[index], flipped: pose.facingLeft)
                            .position(pose.center)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sprite(_ image: CGImage?, flipped: Bool) -> some View {
        PixelImageView(image, size: CGSize(width: WalkPath.size, height: WalkPath.size))
            .scaleEffect(x: flipped ? -1 : 1, y: 1)
    }
}

/// The walk, as a pure function of time (16 s loop).
enum WalkPath {
    static let size: CGFloat = 32
    static let period: Double = 16

    enum Side { case left, right }

    struct Pose {
        var center: CGPoint
        var hopping: Bool
        var facingLeft: Bool
        var frameClock: Double
    }

    /// Sitting next to the island, vertically centred on it.
    static func seat(_ side: Side, island r: CGRect) -> CGPoint {
        let dx = size / 2 + 8
        return CGPoint(x: side == .right ? r.maxX + dx : r.minX - dx, y: r.midY)
    }

    /// Inside the island (hidden behind the black pill drawn by iOS).
    static func hidden(_ side: Side, island r: CGRect) -> CGPoint {
        CGPoint(x: side == .right ? r.maxX - size / 2 - 4 : r.minX + size / 2 + 4, y: r.midY)
    }

    static func pose(at t: Double, island r: CGRect) -> Pose {
        let u = t.truncatingRemainder(dividingBy: period)
        let below = r.maxY + size / 2 + 6
        func mix(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint {
            let e = k * k * (3 - 2 * k)
            return CGPoint(x: a.x + (b.x - a.x) * e, y: a.y + (b.y - a.y) * e)
        }
        func hop(_ p: CGPoint, _ k: Double, height: Double = 6) -> CGPoint {
            CGPoint(x: p.x, y: p.y - abs(sin(k * .pi * 4)) * height)
        }
        switch u {
        case ..<1.2:
            let k = u / 1.2
            return Pose(center: hop(mix(hidden(.right, island: r), seat(.right, island: r), k), k, height: 4),
                        hopping: true, facingLeft: false, frameClock: u)
        case ..<5:
            return Pose(center: seat(.right, island: r), hopping: false, facingLeft: true, frameClock: u)
        case ..<8.5:
            let k = (u - 5) / 3.5
            let start = seat(.right, island: r), end = seat(.left, island: r)
            let p: CGPoint
            if k < 0.2 {
                p = mix(start, CGPoint(x: start.x, y: below), k / 0.2)
            } else if k < 0.8 {
                p = mix(CGPoint(x: start.x, y: below), CGPoint(x: end.x, y: below), (k - 0.2) / 0.6)
            } else {
                p = mix(CGPoint(x: end.x, y: below), end, (k - 0.8) / 0.2)
            }
            return Pose(center: hop(p, k * 3), hopping: true, facingLeft: true, frameClock: u)
        case ..<12.5:
            return Pose(center: seat(.left, island: r), hopping: false, facingLeft: false, frameClock: u)
        case ..<13.7:
            let k = (u - 12.5) / 1.2
            return Pose(center: hop(mix(seat(.left, island: r), hidden(.left, island: r), k), k, height: 4),
                        hopping: true, facingLeft: false, frameClock: u)
        default:
            return Pose(center: hidden(.right, island: r), hopping: false, facingLeft: false, frameClock: u)
        }
    }
}
