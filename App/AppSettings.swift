import Foundation
import PetCore

/// User settings (UserDefaults). Views use `@AppStorage` with the same keys
/// and defaults.
struct AppSettings: Sendable {
    enum Key {
        static let petID = "settings.petID"
        static let mode = "settings.animationMode"
        static let autoRestart = "settings.autoRestart"
        static let quietHours = "settings.quietHours"
        static let wakeNotification = "settings.wakeNotification"
        static let artChannel = "settings.artChannel"
        static let diagnostics = "settings.diagnostics"
        static let onboardingDone = "settings.onboardingDone"
        /// Wandering pet: it walks around the real Dynamic Island while the app is open.
        static let walk = "settings.walk"
        /// Where it walks when on (`WalkMode`): around the island or in all the app.
        static let walkMode = "settings.walkMode"
        /// Diagnostics: outline where the app thinks the island is.
        static let islandOutline = "diagnostics.islandOutline"
        /// UI tests (CI): a fixed wandering-pet stroll (seed).
        static let uiTestWalkSeed = "uiTestWalkSeed"
        /// UI tests (CI): start the Live Activity at launch.
        static let uiTestAutoStart = "uiTestAutoStart"
        /// UI tests (CI): cycle the island through styles and clips (widget cost).
        static let uiTestPerfSweep = "uiTestPerfSweep"
        /// UI tests (CI): Live Activity with empty compact views (island measure).
        static let uiTestGeometryProbe = "uiTestGeometryProbe"
        /// UI tests (CI memory budget): "style/clip" for the active pet from its
        /// first drawing, e.g. "claySticker/idle".
        static let uiTestScenario = "uiTestScenario"
        /// UI tests (CI): "Pet from a photo" opens with a synthetic cut-out cat
        /// (no photo picker, no Vision).
        static let uiTestPhotoPet = "uiTestPhotoPet"
        /// UI tests: a pet from a photo ("Micio") and one from the Pet Maker ("Fatto a mano") in the library.
        static let uiTestSamplePets = "uiTestSamplePets"
        /// Diagnostics and CI: the compact island shows the frame-rate probe.
        static let fpsProbe = "diagnostics.fpsProbe"
    }

    var petID: String
    var mode: PetAnimationMode
    /// Schedule a new Live Activity when the current one reaches 8 hours.
    var autoRestart: Bool
    /// Do not bring the pet back between 22:00 and 8:00.
    var quietHours: Bool
    /// Local notification when the pet leaves the island.
    var wakeNotification: Bool
    var artChannel: ArtChannel
    var diagnostics: Bool

    static var current: AppSettings {
        let d = UserDefaults.standard
        return AppSettings(
            petID: d.string(forKey: Key.petID) ?? BuiltInPets.nuvola.id,
            mode: d.string(forKey: Key.mode).flatMap(PetAnimationMode.init(rawValue:)) ?? .timer,
            autoRestart: d.object(forKey: Key.autoRestart) as? Bool ?? true,
            quietHours: d.object(forKey: Key.quietHours) as? Bool ?? true,
            wakeNotification: d.object(forKey: Key.wakeNotification) as? Bool ?? true,
            artChannel: d.string(forKey: Key.artChannel).flatMap(ArtChannel.init(rawValue:)) ?? .auto,
            diagnostics: d.bool(forKey: Key.diagnostics)
        )
    }
}
