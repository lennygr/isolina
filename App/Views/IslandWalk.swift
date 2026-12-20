import PetCore
import PetCoreUI
import SwiftUI
import UIKit

/// Where the Dynamic Island is. iOS has no public API for it, so the resting
/// island is looked up by model, in native pixels (pixels / native scale also
/// covers Display Zoom). Measured by CI in the iOS 27.2 simulator (workflow
/// `island-geometry`, `Tools/ci/measure_island.py`): height and distance from
/// the top on every model. The simulator draws the island only while an
/// activity is in it; the resting width (376 px) was caught on iPhone 17 Pro
/// and 17 Pro Max just before an activity with empty compact views widened it
/// to 418 px. On the other models the width is that settled width minus the
/// same 42 px (inferred): the walk keeps a margin for that.
struct IslandGeometry: Equatable {
    /// Island in points, in portrait window coordinates.
    var rect: CGRect
    var source: Source

    enum Source: Equatable {
        /// Measured (or inferred) for this model.
        case table
        /// Model not in the table: estimated from the top safe area.
        case estimate
    }

    struct Pixels: Equatable {
        var width: CGFloat
        var height: CGFloat
        var top: CGFloat
    }

    static let byModel: [String: Pixels] = [
        "iPhone17,3": Pixels(width: 375, height: 110, top: 34), // iPhone 16 (width inferred)
        "iPhone17,4": Pixels(width: 376, height: 110, top: 34), // iPhone 16 Plus (width inferred)
        "iPhone17,1": Pixels(width: 376, height: 110, top: 42), // iPhone 16 Pro (width inferred)
        "iPhone17,2": Pixels(width: 376, height: 110, top: 42), // iPhone 16 Pro Max (width inferred)
        "iPhone18,3": Pixels(width: 376, height: 110, top: 42), // iPhone 17 (width inferred)
        "iPhone18,1": Pixels(width: 376, height: 110, top: 42), // iPhone 17 Pro
        "iPhone18,2": Pixels(width: 376, height: 110, top: 42), // iPhone 17 Pro Max
        "iPhone18,4": Pixels(width: 376, height: 110, top: 60), // iPhone Air (width inferred)
        "iPhone19,2": Pixels(width: 284, height: 110, top: 42), // iPhone 18 Pro (width inferred)
        "iPhone19,3": Pixels(width: 284, height: 110, top: 42), // iPhone 18 Pro Max (width inferred)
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
              let scene = UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene
        else { return nil }
        let scale = scene.screen.nativeScale
        let model = DeviceInfo.model
        if let px = byModel[model] ?? sameAs[model].flatMap({ byModel[$0] }) {
            let size = CGSize(width: px.width / scale, height: px.height / scale)
            return IslandGeometry(rect: CGRect(x: (windowWidth - size.width) / 2, y: px.top / scale,
                                               width: size.width, height: size.height), source: .table)
        }
        let safeTop = scene.keyWindow?.safeAreaInsets.top ?? scene.windows.first?.safeAreaInsets.top ?? 0
        return IslandStroll.estimatedIsland(windowWidth: windowWidth, safeTop: safeTop, nativeScale: scale)
            .map { IslandGeometry(rect: $0, source: .estimate) }
    }
}

/// "Pet giramondo": with the app open iOS hides our Live Activity, so the
/// pet comes out of the real Dynamic Island, walks around it and does
/// something next to it (`IslandStroll`). Tapping it gets a heart. With
/// Reduce Motion it walks slower, without jumps or bounces, and the heart
/// rises slowly. Diagnostics can outline where the app thinks the island is.
struct IslandWalkOverlay: View {
    let pet: PetLibrary.Entry
    /// The wandering pet (Settings).
    let walks: Bool
    /// Diagnostics: draw where the app thinks the island is.
    let outline: Bool
    @Environment(PetLibraryStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = Date()
    @State private var seed = IslandWalkOverlay.initialSeed
    @State private var reaction: Date?
    /// Seconds the stroll stood still for earlier hearts.
    @State private var pausedBefore: Double = 0
    @State private var taps = 0

    /// The heart, slower with Reduce Motion.
    private var reactionLength: Double { reduceMotion ? 2.4 : 1.6 }

    /// UI tests pick the stroll; otherwise a new one at every launch.
    static var initialSeed: UInt64 {
        let fixed = UserDefaults.standard.integer(forKey: AppSettings.Key.uiTestWalkSeed)
        return fixed > 0 ? UInt64(fixed) : UInt64.random(in: 1...UInt64.max)
    }

    var body: some View {
        GeometryReader { geo in
            if let island = IslandGeometry.current(windowWidth: geo.size.width) {
                ZStack(alignment: .topLeading) {
                    if outline { IslandOutline(rect: island.rect) }
                    if walks { stroller(island.rect, in: geo.size) }
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        // Every time the app opens, the pet comes out and goes all around the island.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                start = Date()
                reaction = nil
                pausedBefore = 0
            }
        }
    }

    /// The pet, masked out where the island is (it disappears inside it).
    private func stroller(_ island: CGRect, in size: CGSize) -> some View {
        let art = store.artwork(pet)
        // Crisp: a whole number of screen pixels per art pixel, about 128 px (42.7 pt at 3x).
        let pixels = CGFloat(store.images(pet, .idle).first?.width ?? 32)
        let side = pixels * max(1, (128 / pixels).rounded()) / displayScale
        let stroll = IslandStroll(island: island, size: side, kinds: Set(art.availableAnimations), seed: seed,
                                  calm: reduceMotion)
        return TimelineView(.animation) { context in
            sprite(stroll, art, at: context.date, side: side)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .mask { IslandCutout(island: island).fill(style: FillStyle(eoFill: true)) }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        // Now and then a little sound while it wanders (app open only).
        .task(id: pet.id) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 20...40)))
                if !Task.isCancelled, UIApplication.shared.applicationState == .active { PetSounds.wander(pet) }
            }
        }
    }

    @ViewBuilder
    private func sprite(_ stroll: IslandStroll, _ art: PetArtwork, at date: Date, side: CGFloat) -> some View {
        let length = reactionLength
        let sinceTap = reaction.map { date.timeIntervalSince($0) }
        let reacting = sinceTap.flatMap { $0 >= 0 && $0 < length ? $0 : nil }
        let paused = pausedBefore + min(length, max(0, sinceTap ?? 0))
        let pose = stroll.pose(at: date.timeIntervalSince(start) - paused)
        if pose.visible {
            let kind: PetAnimationKind = reacting == nil ? pose.kind : stroll.kinds.contains(.love) ? .love : .happy
            let frames = store.images(pet, kind)
            let clip = art.clip(kind)
            // Walking moves at least 4 frames per second, even with 1 fps art.
            let fps = Double(pose.phase == .walking ? max(4, clip.fps) : clip.fps)
            let time = reacting ?? pose.clipTime
            let index = frames.isEmpty ? 0 : Int(time * fps) % frames.count
            ZStack(alignment: .topLeading) {
                PixelImageView(frames.isEmpty ? nil : frames[index], size: CGSize(width: side, height: side))
                    .scaleEffect(x: pose.facingLeft ? -1 : 1, y: pose.upsideDown ? -1 : 1)
                    .contentShape(Rectangle())
                    .onTapGesture { tapped() }
                if let reacting {
                    heart(after: reacting, side: side, below: pose.upsideDown)
                }
            }
            .offset(x: snap(pose.center.x - side / 2), y: snap(pose.center.y - side / 2))
        }
    }

    /// A pixel heart rising (and fading) from the pet's head.
    private func heart(after t: Double, side: CGFloat, below: Bool) -> some View {
        let size = 48 / displayScale
        let k = t / reactionLength
        let rise = CGFloat(k) * (reduceMotion ? 12 : 22)
        let y = below ? side + 2 + rise : -size - 2 - rise
        return PixelImageView(IslandWalkOverlay.heartImage, size: CGSize(width: size, height: size))
            .opacity(1 - k * k)
            .offset(x: snap((side - size) / 2), y: snap(y))
            .allowsHitTesting(false)
    }

    private static let heartImage: CGImage? = PetBadges.frames(.heart).first
        .flatMap { SpriteImage.cgImages([$0], palette: PetBadges.palette).first }

    private func tapped() {
        let now = Date()
        if let reaction {
            if now.timeIntervalSince(reaction) < reactionLength { return }
            pausedBefore += reactionLength
        }
        reaction = now
        taps += 1
        PetSounds.play(.heart, for: pet)
    }

    /// On the screen's pixel grid: the sprite stays crisp.
    private func snap(_ v: CGFloat) -> CGFloat {
        (v * displayScale).rounded() / displayScale
    }
}

/// Everything but the island and the screen above it: inside the island the
/// pet is hidden even where the black outline is a little off.
struct IslandCutout: Shape {
    let island: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        let band = CGRect(x: island.minX, y: rect.minY - 1, width: island.width,
                          height: island.maxY - rect.minY + 1)
        let radius = island.height / 2
        path.addPath(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius).path(in: band))
        return path
    }
}

/// Diagnostics: where the app thinks the island is. A pale fill inside and a
/// ring just outside: when the geometry is right, the black island covers the
/// fill and an even ring shows around it.
struct IslandOutline: View {
    let rect: CGRect

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(Theme.rose.opacity(0.45))
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
            Capsule()
                .strokeBorder(Theme.rose, lineWidth: 1.5)
                .frame(width: rect.width + 5, height: rect.height + 5)
                .offset(x: rect.minX - 2.5, y: rect.minY - 2.5)
        }
        .allowsHitTesting(false)
    }
}
