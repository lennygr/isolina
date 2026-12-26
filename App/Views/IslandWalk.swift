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
/// pet comes out of the real Dynamic Island and walks around it
/// (`IslandStroll`); "in all the app" it now and then comes down and strolls
/// along the edges of the screen (`CourtyardStroll`), pausing in the day's
/// activity. It never takes a tap (`allowsHitTesting(false)`), steps aside on
/// creation screens, with the keyboard and while scrolling, stops in the
/// background, and with Reduce Motion or Low Power Mode walks slower with
/// fewer frames. Diagnostics can outline where the app thinks the island is.
struct IslandWalkOverlay: View {
    let pet: PetLibrary.Entry
    /// The wandering pet (Settings).
    let mode: WalkMode
    /// Diagnostics: draw where the app thinks the island is.
    let outline: Bool
    @Environment(PetLibraryStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = Date()
    @State private var seed = IslandWalkOverlay.initialSeed
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var courtyard: CourtyardState { CourtyardState.shared }
    private var day: DayController { DayController.shared }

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
                    if mode != .off { stroller(island.rect, in: geo.size) }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        // Every time the app opens, the pet comes out and goes all around the island.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { start = Date() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            courtyard.keyboard = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            courtyard.keyboard = false
        }
    }

    private var calm: Bool { reduceMotion || lowPower }

    /// The day's activity, for the pauses (and its object and clothes).
    private var dayActivity: DayActivity? {
        DayController.isActive && day.decision.reason != .idle ? day.decision.activity : nil
    }

    /// Where the courtyard is: under the island, inside the margins, above the tab bar.
    private func area(_ island: CGRect, in size: CGSize) -> CGRect {
        let scene = UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene
        let bottom = scene?.keyWindow?.safeAreaInsets.bottom ?? 34
        let top = island.maxY + 6
        // The tab bar (floating in iOS 26) and its margin.
        return CGRect(x: 4, y: top, width: size.width - 8, height: max(0, size.height - bottom - 66 - top))
    }

    /// The pet, masked out where the island is (it disappears inside it).
    private func stroller(_ island: CGRect, in size: CGSize) -> some View {
        let art = store.artwork(pet)
        let pixels = CGFloat(store.images(pet, .idle).first?.width ?? 32)
        // Crisp: a whole number of screen pixels per art pixel. Around the
        // island about 128 px (42.7 pt at 3x); in the courtyard 32–40 pt.
        let target: CGFloat = mode == .app ? 120 : 128
        let side = pixels * max(1, (target / pixels).rounded(mode == .app ? .down : .toNearestOrAwayFromZero)) / displayScale
        let kinds = Set(art.availableAnimations)
        let ring = IslandStroll(island: island, size: side, kinds: kinds, seed: seed, calm: calm)
        let yard = CourtyardStroll(island: island, size: side, kinds: kinds, seed: seed, calm: calm,
                                   area: area(island, in: size),
                                   rest: dayActivity == nil ? nil : day.decision.animation)
        let paused = scenePhase != .active
        return TimelineView(.animation(minimumInterval: calm ? 1.0 / 12 : 1.0 / 30, paused: paused)) { context in
            let t = context.date.timeIntervalSince(start)
            let pose = mode == .app ? yard.pose(at: t) : ring.pose(at: t)
            // Off the island band, the courtyard pet steps aside when asked.
            let away = mode == .app && courtyard.hides && pose.center.y > ring.belowY + side
            sprite(pose, art, side: side)
                .opacity(away ? 0 : pose.opacity)
                .animation(.easeInOut(duration: 0.4), value: away)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .mask { IslandCutout(island: island).fill(style: FillStyle(eoFill: true)) }
    }

    @ViewBuilder
    private func sprite(_ pose: IslandStroll.Pose, _ art: PetArtwork, side: CGFloat) -> some View {
        if pose.visible {
            let wear = DayController.isActive ? day.decision.wear : []
            let frames = store.dayImages(pet, dayActivity, wear: wear, kind: pose.kind).body
            let clip = art.clip(pose.kind)
            // Walking moves at least 4 frames per second, even with 1 fps art.
            let fps = Double(pose.phase == .walking ? max(4, clip.fps) : clip.fps) * (calm ? 0.6 : 1)
            let index = frames.isEmpty ? 0 : Int(pose.clipTime * fps) % frames.count
            PixelImageView(frames.isEmpty ? nil : frames[index], size: CGSize(width: side, height: side))
                .scaleEffect(x: pose.facingLeft ? -1 : 1, y: pose.upsideDown ? -1 : 1)
                .offset(x: snap(pose.center.x - side / 2), y: snap(pose.center.y - side / 2))
        }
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
