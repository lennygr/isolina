import AppIntents
import Foundation

/// "Sveglia il pet": puts the pet back in the island (Shortcuts, Siri,
/// automations). Runs in the app process without opening the app.
struct WakePetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Wake the pet"
    static let description: IntentDescription? = IntentDescription("Puts your pet back in the Dynamic Island.")

    @MainActor
    func perform() async throws -> some IntentResult {
        await PetActivityController.shared.start()
        return .result()
    }
}

/// Takes the pet out of the island.
struct BringPetHomeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Bring the pet home"
    static let description: IntentDescription? = IntentDescription("Takes your pet out of the Dynamic Island.")

    @MainActor
    func perform() async throws -> some IntentResult {
        await PetActivityController.shared.stop()
        return .result()
    }
}

struct IsolinaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: WakePetIntent(),
                    phrases: ["Wake my \(.applicationName) pet", "Wake up \(.applicationName)"],
                    shortTitle: "Wake the pet", systemImageName: "sparkles")
        AppShortcut(intent: BringPetHomeIntent(),
                    phrases: ["Bring my \(.applicationName) pet home"],
                    shortTitle: "Bring home", systemImageName: "house.fill")
        AppShortcut(intent: DancePetIntent(),
                    phrases: ["Make my \(.applicationName) pet dance"],
                    shortTitle: "Dance to the music", systemImageName: "music.note")
        AppShortcut(intent: PetDayAutomaticIntent(),
                    phrases: ["Put my \(.applicationName) pet back on automatic"],
                    shortTitle: "Back to automatic", systemImageName: "wand.and.stars")
    }
}
