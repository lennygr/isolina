import AppIntents
import Foundation
import PetCore
import WidgetKit

/// A pet the widget can show: "Active pet", a built-in pet or one you made.
struct PetWidgetEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Pet"
    static let defaultQuery = PetWidgetQuery()
    static let activeID = "active"

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    static var active: PetWidgetEntity { PetWidgetEntity(id: activeID, name: String(localized: "Active pet")) }
}

struct PetWidgetQuery: EntityQuery {
    init() {}

    static func all() -> [PetWidgetEntity] {
        let mine = (WidgetSnapshot.load()?.pets ?? []).map { PetWidgetEntity(id: $0.id, name: $0.name) }
        return [.active] + BuiltInPets.all.map { PetWidgetEntity(id: $0.id, name: $0.name) } + mine
    }

    func entities(for identifiers: [String]) async throws -> [PetWidgetEntity] {
        Self.all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [PetWidgetEntity] { Self.all() }

    func defaultResult() async -> PetWidgetEntity? { .active }
}

/// The widget's settings: which pet.
struct PetWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Pet"
    static let description: IntentDescription? = IntentDescription("Choose the pet the widget shows.")

    @Parameter(title: "Pet")
    var pet: PetWidgetEntity?

    /// Diagnostics: shows where the pet came from (file, island, cache, scelto,
    /// fallback) and how many Live Activities the widget sees.
    @Parameter(title: "Show the source (Diagnostics)", default: false)
    var showSource: Bool

    init() {}
}

/// "Coccola": the widget's pet is cuddled at once, without opening the app.
struct CuddlePetIntent: AppIntent {
    static let title: LocalizedStringResource = "Cuddle the pet"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        WidgetCuddle.mark()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// When the last cuddle was given (the App Group if there is one, else the widget's own defaults).
enum WidgetCuddle {
    static let key = "widget.cuddledAt"
    /// How long the pet shows its love.
    static let lasts: TimeInterval = 60

    private static var defaults: UserDefaults {
        AppGroup.container(writable: false).flatMap { UserDefaults(suiteName: $0.id) } ?? .standard
    }

    static func mark(at date: Date = .now) { defaults.set(date, forKey: key) }

    static var last: Date? { defaults.object(forKey: key) as? Date }
}
