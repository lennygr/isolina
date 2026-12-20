import Foundation
import UserNotifications

/// Phase 4's pet sounds are gone (they come back, redone, later). Once, at the
/// first launch of this version: no more notes with the pet's sound, no files
/// left in `Library/Sounds`, no sound settings.
enum LegacySoundCleanup {
    private static let doneKey = "cleanup.phase4Sounds"

    static func runOnce() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        // The notes Phase 4 scheduled ("isolina.pet.0" ...), delivered ones too.
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier).filter { $0.hasPrefix("isolina.pet.") }
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        }
        center.getDeliveredNotifications { notes in
            let ids = notes.map(\.request.identifier).filter { $0.hasPrefix("isolina.pet.") }
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        }
        // The voices written for notes and island alerts.
        let folder = URL.libraryDirectory.appending(path: "Sounds", directoryHint: .isDirectory)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files where file.hasPrefix("isolina-") && file.hasSuffix(".caf") {
            try? FileManager.default.removeItem(at: folder.appending(path: file))
        }
        for key in ["settings.sounds", "settings.soundVolume", "settings.petNotes",
                    "settings.notesQuietStart", "settings.notesQuietEnd", "settings.voiceAlerts"] {
            defaults.removeObject(forKey: key)
        }
        defaults.set(true, forKey: doneKey)
    }
}
