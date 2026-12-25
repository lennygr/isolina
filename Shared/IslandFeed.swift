@preconcurrency import ActivityKit
import Foundation

/// What the widget shows, in order: the app's file (App Group), the pet in
/// the island (Live Activity), the last pet seen in the island, Nuvola.
/// A pet chosen in the widget's settings goes over the active one.
enum IslandFeed {
    private static let key = "widget.island"

    static func current(now: Date = .now) -> WidgetSnapshot {
        if let file = WidgetSnapshot.load() { return file }
        if let island = live(now: now) {
            remember(island)
            return island
        }
        return remembered() ?? .fallback
    }

    /// The newest Live Activity in the island (not one that is only scheduled).
    static func live(now: Date) -> WidgetSnapshot? {
        guard let activity = Activity<PetActivityAttributes>.activities.last(where: { $0.activityState == .active })
        else { return nil }
        let attributes = activity.attributes
        // CI's probe activities draw no pet.
        guard attributes.geometryProbe != true, attributes.fpsProbe != true else { return nil }
        return WidgetSnapshot(island: attributes, state: activity.content.state,
                              staleDate: activity.content.staleDate, at: now)
    }

    /// Kept in the widget's own storage (on the phone only) for when the island is empty.
    static func remember(_ s: WidgetSnapshot) {
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func remembered() -> WidgetSnapshot? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }
}
