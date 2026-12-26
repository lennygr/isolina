@preconcurrency import ActivityKit
import WidgetKit
import Foundation
import PetCore

/// A Live Activity as seen by the UI (Sendable, unlike `Activity`).
struct PetActivitySnapshot: Identifiable, Hashable, Sendable {
    let id: String
    let state: ActivityState
    let petID: String
    let animation: PetAnimationKind
}

/// Thin wrapper around ActivityKit. `Activity` objects never leave these
/// functions: callers only see ids and snapshots.
enum ActivityService {
    static var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    static func snapshots() -> [PetActivitySnapshot] {
        Activity<PetActivityAttributes>.activities.map {
            PetActivitySnapshot(id: $0.id, state: $0.activityState,
                                petID: $0.content.state.pet?.id ?? $0.attributes.petID,
                                animation: $0.content.state.animation)
        }
    }

    /// Starts a Live Activity now.
    static func request(attributes: PetActivityAttributes, state: PetActivityAttributes.ContentState) throws -> String {
        let id = try Activity.request(attributes: attributes, content: content(state), pushType: nil).id
        WidgetCenter.shared.reloadAllTimelines()
        return id
    }

    /// The newest activity is the most relevant: if, with the app closed,
    /// several are live for a while, the island shows the latest.
    static func content(_ state: PetActivityAttributes.ContentState) -> ActivityContent<PetActivityAttributes.ContentState> {
        ActivityContent(state: state, staleDate: nil, relevanceScore: max(0, state.epoch.timeIntervalSince1970 / 1e6))
    }

    /// iOS refused because too many activities are open or scheduled.
    static func isTooMany(_ error: Error) -> Bool {
        switch error as? ActivityAuthorizationError {
        case .targetMaximumExceeded?, .globalMaximumExceeded?: true
        default: false
        }
    }

    /// Asks the system to start a Live Activity at `date`, even with the app
    /// in the background (iOS 26).
    static func schedule(attributes: PetActivityAttributes, state: PetActivityAttributes.ContentState,
                         at date: Date, alert: AlertConfiguration) throws -> String {
        try Activity.request(attributes: attributes, content: content(state),
                             pushType: nil, style: .standard, alertConfiguration: alert, start: date).id
    }

    static func update(id: String, state: PetActivityAttributes.ContentState) async {
        for activity in Activity<PetActivityAttributes>.activities where activity.id == id {
            await activity.update(content(state))
        }
        // The Home and Lock Screen widgets read the island when there is no App Group.
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Ends the activities with `ids` (all of them when nil), pending ones included.
    static func end(ids: Set<String>?) async {
        for activity in Activity<PetActivityAttributes>.activities where ids?.contains(activity.id) ?? true {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
