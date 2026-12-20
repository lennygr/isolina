import AppIntents
import Foundation
import PetCore

/// The activities of "the pet's day" in Shortcuts.
extension DayActivity: @retroactive AppEnum {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Activity"
    public static let caseDisplayRepresentations: [DayActivity: DisplayRepresentation] = [
        .idle: "Purring softly",
        .sleeping: "Sweet dreams",
        .wakingUp: "Waking up",
        .breakfast: "Having breakfast",
        .working: "Working",
        .studying: "Studying",
        .reading: "Reading",
        .walking: "Out for a walk",
        .running: "Running",
        .workout: "Working out",
        .cycling: "Cycling",
        .swimming: "Swimming in the sea",
        .sunbathing: "Sunbathing",
        .shopping: "Shopping",
        .lunch: "Having lunch",
        .snack: "Snack time",
        .nap: "Napping",
        .cooking: "Cooking",
        .dinner: "Having dinner",
        .aperitif: "Aperitivo time",
        .relaxing: "Relaxing with TV",
        .driving: "In the car",
        .train: "On the train",
        .plane: "Flying",
        .party: "Partying",
        .yoga: "Doing yoga",
        .gaming: "Playing video games",
        .charging: "Eating with the phone",
        .lowBattery: "Low on energy",
        .powerSaving: "Sleeping to save energy",
        .dancing: "Dancing to your music",
        .gardening: "Gardening",
        .picnic: "Having a picnic",
    ]
}

/// "Set the pet's activity": for an hour, like choosing it in the app
/// (Shortcuts automations at exact times, with the app closed).
struct SetPetActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Set the pet's activity"
    static let description: IntentDescription? = IntentDescription("Your pet does this for an hour, then goes back to automatic.")

    @Parameter(title: "Activity")
    var activity: DayActivity

    @MainActor
    func perform() async throws -> some IntentResult {
        DayController.shared.choose(activity)
        await PetActivityController.shared.dayChanged()
        return .result()
    }
}

/// "Pet on automatic": back to the routine and the signals, and the island updated.
struct PetDayAutomaticIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pet on automatic"
    static let description: IntentDescription? = IntentDescription("Your pet follows your day again (and the island is updated).")

    @MainActor
    func perform() async throws -> some IntentResult {
        DayController.shared.choose(nil)
        await PetActivityController.shared.dayChanged()
        return .result()
    }
}
