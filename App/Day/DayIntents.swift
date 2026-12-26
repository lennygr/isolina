import AppIntents
import Foundation
import PetCore

/// The activities of "the pet's day" in Shortcuts. AppIntents reads only
/// enums of the app itself (not of PetCore): a copy with the same names.
enum PetActivityChoice: String, AppEnum {
    case idle, sleeping, wakingUp, breakfast, working, studying, reading, walking, running, workout, cycling, swimming, sunbathing, shopping, lunch, snack, nap, cooking, dinner, aperitif, relaxing, driving, train, plane, party, yoga, gaming, charging, lowBattery, powerSaving, dancing, gardening, picnic

    var activity: DayActivity { DayActivity(rawValue: rawValue) ?? .idle }

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Activity"
    static let caseDisplayRepresentations: [PetActivityChoice: DisplayRepresentation] = [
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
    var activity: PetActivityChoice

    @MainActor
    func perform() async throws -> some IntentResult {
        DayController.shared.choose(activity.activity)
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

/// "Dance": the pet dances for an hour (Shortcuts automation "When I open
/// Spotify / Music / YouTube Music", since iOS does not tell apps about music).
struct DancePetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Dance to the music"
    static let description: IntentDescription? = IntentDescription("Your pet dances, then goes back to automatic after an hour (or with Back to automatic).")

    @MainActor
    func perform() async throws -> some IntentResult {
        DayController.shared.choose(.dancing)
        await PetActivityController.shared.dayChanged()
        return .result()
    }
}
