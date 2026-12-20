import AppIntents
import Foundation
import PetCore

/// The Focus modes the pet knows, in the Focus filter (an enum of the app:
/// AppIntents does not read PetCore's).
enum PetFocusChoice: String, AppEnum {
    case sleep, work, fitness, driving, reading, personal

    var focus: DaySignals.Focus { DaySignals.Focus(rawValue: rawValue) ?? .personal }

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Focus"
    static let caseDisplayRepresentations: [PetFocusChoice: DisplayRepresentation] = [
        .sleep: "Sleep",
        .work: "Work",
        .fitness: "Fitness",
        .driving: "Driving",
        .reading: "Reading focus",
        .personal: "Personal",
    ]
}

/// Focus filter: in Settings › Focus › (a Focus) › Focus filters › Isolina,
/// one chooses which Focus it is; while it is on, the pet follows it.
/// iOS does not tell apps which Focus is on: the filter is how it says it.
/// When the Focus ends, iOS runs the filter again with no Focus chosen.
struct PetFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Your pet's day"
    static let description: IntentDescription? = IntentDescription("While this Focus is on, your pet does what goes with it (Sleep: it sleeps, Work: it works…).")

    @Parameter(title: "Focus")
    var focus: PetFocusChoice?

    var displayRepresentation: DisplayRepresentation {
        guard let focus, let shown = Self.caseTitle(focus) else { return DisplayRepresentation(title: "Isolina") }
        return DisplayRepresentation(title: "Isolina", subtitle: shown)
    }

    private static func caseTitle(_ f: PetFocusChoice) -> LocalizedStringResource? {
        PetFocusChoice.caseDisplayRepresentations[f]?.title
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        DayController.shared.setFocus(focus?.focus)
        await PetActivityController.shared.dayChanged()
        return .result()
    }
}
