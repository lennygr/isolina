import Foundation

/// What the app found when it came to the foreground, before tidying up
/// (Diagnostics): was the pet's Live Activity still there? If it was and the
/// pet had vanished from the island, the widget extension was not drawing it
/// (a crash, or too much memory); if not, iOS or the user had closed it.
struct OpeningCheck: Codable, Equatable, Identifiable {
    enum Found: String, Codable {
        /// Still running (or stale).
        case active
        /// Ended or dismissed.
        case closed
        /// No activity at all.
        case missing
        /// The user had brought the pet home.
        case atHome
    }

    var at: Date
    var found: Found
    /// ActivityKit's state of the pet's activity, as is.
    var state: String?
    var id: Date { at }

    private static let key = "diagnostics.openings"

    static func load() -> [OpeningCheck] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([OpeningCheck].self, from: data)) ?? []
    }

    static func save(_ list: [OpeningCheck]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: key)
    }
}
