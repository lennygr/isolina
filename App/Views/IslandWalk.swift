import PetCore
import PetCoreUI
import SwiftUI
import UIKit

/// Where the Dynamic Island is. iOS has no public API for it, so the island
/// is looked up by model. Sizes are native pixels measured by CI (workflow
/// `island-geometry`, iOS 27.2 simulator, `Tools/ci/measure_island.py`). The
/// simulator leaves the resting island out of screenshots, so it is measured
/// active with empty compact views: the resting island may be a few points
/// narrower, and the walk keeps margins for that. Pixels / native scale also
/// covers Display Zoom.
struct IslandGeometry: Equatable {
    /// Island in points, in portrait window coordinates.
    var rect: CGRect

    struct Pixels: Equatable {
        var width: CGFloat
        var height: CGFloat
        var top: CGFloat
    }

    static let byModel: [String: Pixels] = [
        "iPhone17,3": Pixels(width: 417, height: 110, top: 34), // iPhone 16
        "iPhone17,4": Pixels(width: 418, height: 110, top: 34), // iPhone 16 Plus
        "iPhone17,1": Pixels(width: 418, height: 110, top: 42), // iPhone 16 Pro
        "iPhone17,2": Pixels(width: 418, height: 110, top: 42), // iPhone 16 Pro Max
        "iPhone18,3": Pixels(width: 418, height: 110, top: 42), // iPhone 17
        "iPhone18,1": Pixels(width: 418, height: 110, top: 42), // iPhone 17 Pro
        "iPhone18,2": Pixels(width: 418, height: 110, top: 42), // iPhone 17 Pro Max
        "iPhone18,4": Pixels(width: 418, height: 110, top: 60), // iPhone Air
        "iPhone19,2": Pixels(width: 326, height: 110, top: 42), // iPhone 18 Pro
        "iPhone19,3": Pixels(width: 326, height: 110, top: 42), // iPhone 18 Pro Max
    ]

    /// Older models the iOS 27 simulator no longer runs, with the same screen
    /// as a measured model (assumed, not measured).
    static let sameAs: [String: String] = [
        "iPhone15,2": "iPhone17,3", // iPhone 14 Pro
        "iPhone15,4": "iPhone17,3", // iPhone 15
        "iPhone16,1": "iPhone17,3", // iPhone 15 Pro
        "iPhone15,3": "iPhone17,4", // iPhone 14 Pro Max
        "iPhone15,5": "iPhone17,4", // iPhone 15 Plus
        "iPhone16,2": "iPhone17,4", // iPhone 15 Pro Max
    ]

    @MainActor static func current(windowWidth: CGFloat) -> IslandGeometry? {
        guard UIDevice.current.userInterfaceIdiom == .phone,
              let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen else { return nil }
        let model = DeviceInfo.model
        guard let px = byModel[model] ?? sameAs[model].flatMap({ byModel[$0] }) else { return nil }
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
        let dx = size / 2 + 4
        return CGPoint(x: side == .right ? r.maxX + dx : r.minX - dx, y: r.midY)
    }

    /// Inside the island, hidden behind the black pill drawn by iOS: 9 pt in
    /// from the measured edge, in case the resting island is narrower.
    static func hidden(_ side: Side, island r: CGRect) -> CGPoint {
        let inset = size / 2 + 9
        return CGPoint(x: side == .right ? r.maxX - inset : r.minX + inset, y: r.midY)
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
