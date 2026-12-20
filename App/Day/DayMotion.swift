import CoreMotion
import Foundation
import PetCore

/// "Motion": walking, running, cycling, by car from the motion coprocessor.
/// Live while the app is open; when iOS wakes it, the last few minutes of
/// history. Nothing is kept: only the motion of right now.
@MainActor
final class DayMotion {
    private let manager = CMMotionActivityManager()
    private let queue = OperationQueue()
    private(set) var current: DaySignals.Motion?
    private var live = false
    var onChange: (() -> Void)?

    static var isAvailable: Bool { CMMotionActivityManager.isActivityAvailable() }
    static var status: CMAuthorizationStatus { CMMotionActivityManager.authorizationStatus() }

    /// Live updates (app open). The first call asks the permission.
    func start() {
        guard Self.isAvailable, !live else { return }
        live = true
        // @Sendable: called on `queue`, not on the main actor.
        manager.startActivityUpdates(to: queue) { @Sendable activity in
            guard let activity else { return }
            let motion = Self.sample(activity).motion
            Task { @MainActor in self.set(motion) }
        }
    }

    func stop() {
        guard live else { return }
        live = false
        manager.stopActivityUpdates()
        current = nil
    }

    /// The last 10 minutes of history (app woken in the background).
    func recent() async {
        guard Self.isAvailable, Self.status == .authorized else { return }
        let now = Date()
        let motion: DaySignals.Motion? = await withCheckedContinuation { continuation in
            manager.queryActivityStarting(from: now.addingTimeInterval(-600), to: now, to: queue) { @Sendable activities, _ in
                continuation.resume(returning: activities?.last.flatMap { Self.sample($0).motion })
            }
        }
        set(motion)
    }

    private func set(_ motion: DaySignals.Motion?) {
        guard motion != current else { return }
        current = motion
        onChange?()
    }

    nonisolated private static func sample(_ a: CMMotionActivity) -> DayMotionSample {
        DayMotionSample(walking: a.walking, running: a.running, cycling: a.cycling, automotive: a.automotive,
                        stationary: a.stationary, confidence: a.confidence.rawValue)
    }
}
