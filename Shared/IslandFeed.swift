@preconcurrency import ActivityKit
import Foundation
import WidgetKit

/// What the widget shows, in order: the app's file (App Group), the pet in
/// the island (Live Activity), the last pet the extension drew in the island,
/// Nuvola. A pet chosen in the widget's settings goes over the active one.
enum IslandFeed {
    private static let key = "widget.island"

    /// Where the snapshot came from, for Diagnostics: file, island, cache or fallback.
    enum Source: String { case file, island, cache, fallback }

    static func current(now: Date = .now) -> WidgetSnapshot { resolve(now: now).snapshot }

    static func resolve(now: Date = .now) -> (snapshot: WidgetSnapshot, source: Source, activities: Int) {
        let activities = Activity<PetActivityAttributes>.activities.count
        if let file = WidgetSnapshot.load() { return (file, .file, activities) }
        if let island = live(now: now) {
            remember(island)
            return (island, .island, activities)
        }
        if let cached = remembered() { return (cached, .cache, activities) }
        return (.fallback, .fallback, activities)
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var lastSeen: Int?
    /// With the App Group the app's file already feeds the widget: nothing to keep.
    private static let hasAppGroup = AppGroup.container(writable: false) != nil

    /// Called each time the extension draws the island. It is the Home
    /// widget's own process, so this works without an App Group even where
    /// `Activity.activities` is empty there: the state is kept and the Home
    /// widget is drawn again (only when the pet, its activity or wear changed).
    static func seen(_ attributes: PetActivityAttributes, _ state: PetActivityAttributes.ContentState,
                     now: Date = .now) {
        guard !hasAppGroup, attributes.geometryProbe != true, attributes.fpsProbe != true else { return }
        var mark = Hasher()
        mark.combine(attributes.petID)
        mark.combine(state.pet)
        mark.combine(state.activity)
        mark.combine(state.animation)
        mark.combine(state.wear)
        mark.combine(state.mode)
        mark.combine(state.routine)
        let value = mark.finalize()
        lock.lock()
        let changed = lastSeen != value
        lastSeen = value
        lock.unlock()
        guard changed else { return }
        remember(WidgetSnapshot(island: attributes, state: state, staleDate: nil, at: now))
        WidgetCenter.shared.reloadTimelines(ofKind: "PetHomeWidget")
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
