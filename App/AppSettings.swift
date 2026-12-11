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
