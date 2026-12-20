import Foundation
import HealthKit
import PetCore

/// "Workouts" (Health): a workout saved in Health (iPhone or Apple Watch)
/// makes the pet do the same for a while; the nights of sleep teach the
/// routine. Read only, on the phone; nothing is written to Health.
/// iOS gives other apps a workout when it is saved, usually at its end:
/// live running is seen by Motion.
@MainActor
final class DayHealth {
    private let store = HKHealthStore()
    private var observer: HKObserverQuery?
    private(set) var workout: DaySignals.Workout?
    private(set) var workoutUntil: Date?
    /// The last error asking for access (e.g. no HealthKit with this signing).
    private(set) var failed = false
    var onChange: (() -> Void)?
    var onSleep: (([DateInterval]) -> Void)?

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// How long the pet keeps doing a workout after it is saved.
    static let afterglow: TimeInterval = 45 * 60

    func start() async {
        guard Self.isAvailable else { return }
        let sleep = HKCategoryType(.sleepAnalysis)
        let workouts = HKObjectType.workoutType()
        do {
            try await store.requestAuthorization(toShare: [], read: [workouts, sleep])
            failed = false
        } catch {
            failed = true
            return
        }
        if observer == nil {
            let query = HKObserverQuery(sampleType: workouts, predicate: nil) { @Sendable _, completion, _ in
                Task { @MainActor in await DayController.shared.healthChanged() }
                completion()
            }
            observer = query
            store.execute(query)
            try? await store.enableBackgroundDelivery(for: workouts, frequency: .immediate)
        }
        await update()
    }

    func stop() {
        if let observer { store.stop(observer) }
        observer = nil
        workout = nil
        workoutUntil = nil
    }

    /// The latest workout (last 3 hours) and the nights of the last 4 weeks.
    func update() async {
        let now = Date()
        let recent = HKQuery.predicateForSamples(withStart: now.addingTimeInterval(-3 * 3600), end: nil, options: [])
        let latest = HKSampleQueryDescriptor(predicates: [.workout(recent)],
                                             sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        if let w = try? await latest.result(for: store).first, now.timeIntervalSince(w.endDate) < Self.afterglow {
            set(Self.kind(w.workoutActivityType), until: w.endDate.addingTimeInterval(Self.afterglow))
        } else {
            set(nil, until: nil)
        }
        let month = HKQuery.predicateForSamples(withStart: now.addingTimeInterval(-DayLearner.window), end: now, options: [])
        let nights = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: month)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        if let samples = try? await nights.result(for: store) {
            let asleep = samples.filter { $0.value != HKCategoryValueSleepAnalysis.inBed.rawValue
                && $0.value != HKCategoryValueSleepAnalysis.awake.rawValue }
            if !asleep.isEmpty { onSleep?(asleep.map { DateInterval(start: $0.startDate, end: $0.endDate) }) }
        }
    }

    private func set(_ w: DaySignals.Workout?, until: Date?) {
        workoutUntil = until
        guard w != workout else { return }
        workout = w
        onChange?()
    }

    private static func kind(_ t: HKWorkoutActivityType) -> DaySignals.Workout {
        switch t {
        case .running: .running
        case .cycling: .cycling
        case .swimming: .swimming
        case .yoga: .yoga
        default: .other
        }
    }
}
