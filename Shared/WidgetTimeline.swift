import Foundation
import PetCore

/// What the Home Screen and Lock Screen widgets need, written by the app in
/// the App Group (`widget.json`): only pets, the day's choices and today's
/// diary, never places or positions. The widget works out the routine's
/// next changes by itself, so the pet changes with the app closed.
struct WidgetSnapshot: Codable, Hashable, Sendable {
    var active: PetPayload
    /// Created pets, for "a pet of your choice" (built-in ones the widget knows).
    var pets: [PetPayload] = []
    var mode: PetAnimationMode = .timer
    /// The decision when the app wrote the file, and until when it holds.
    var now: WidgetStep?
    var nowUntil: Date?
    var options: DayOptions?
    var routine: DayRoutine?
    var weather: DayWeather?
    var birthdays: [DateComponents] = []
    var diary: [DayDiary.Entry] = []
    var written = Date()

    static let fileName = "widget.json"

    static func url(writable: Bool) -> URL? {
        AppGroup.container(writable: writable)?.url.appendingPathComponent(fileName)
    }

    static func load() -> WidgetSnapshot? {
        guard let url = url(writable: false), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Writes the file; true if it changed (then the widgets reload).
    @discardableResult
    func save() -> Bool {
        guard let url = Self.url(writable: true) else { return false }
        var same = self
        if let old = Self.load() { same.written = old.written }
        if let old = Self.load(), old == same { return false }
        guard let data = try? JSONEncoder().encode(self) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    /// The pet with `id` (created, built-in or the active one).
    func pet(id: String?) -> PetPayload {
        guard let id, id != active.id else { return active }
        if let mine = pets.first(where: { $0.id == id }) { return mine }
        return Self.builtIn(id: id) ?? active
    }

    /// A built-in pet without building every drawing (`BuiltInPets.all` would
    /// keep the twelve gallery sheets in the widget's memory).
    static func builtIn(id: String) -> PetPayload? {
        if id == BuiltInPets.nuvola.id { return PetPayload(id: id, name: BuiltInPets.nuvola.name, style: .pixelKawaii) }
        if let name = BuiltInPets.houseDogName(id: id) { return PetPayload(id: id, name: name, style: .pixelKawaii) }
        if let recipe = StarterPets.recipe(id: id) {
            return PetPayload(id: id, name: recipe.name, style: .pixelKawaii, recipe: recipe)
        }
        guard id.hasPrefix("gallery-"), BuiltInPets.handDrawn(id: id) != nil else { return nil }
        return PetPayload(id: id, name: id.dropFirst("gallery-".count).capitalized, style: .pixelKawaii)
    }

    /// Without the app's file (no App Group): Nuvola, idle.
    static var fallback: WidgetSnapshot {
        WidgetSnapshot(active: builtIn(id: BuiltInPets.nuvola.id)
            ?? PetPayload(id: BuiltInPets.nuvola.id, name: BuiltInPets.nuvola.name, style: .pixelKawaii))
    }
}

// In an extension: the memberwise initialiser stays.
extension WidgetSnapshot {
    /// Without the App Group: what the island shows (pet, pose, activity,
    /// clothes) and the routine's times it carries; the routine's next
    /// changes are worked out here, like with the app's file.
    init(island attributes: PetActivityAttributes, state: PetActivityAttributes.ContentState,
         staleDate: Date?, at now: Date = .now) {
        let pet = state.pet ?? Self.builtIn(id: attributes.petID)
            ?? PetPayload(id: attributes.petID, name: attributes.petName, style: .pixelKawaii)
        self.init(active: pet)
        mode = state.mode
        let mood: PetAnimationKind? = state.activity == nil && state.animation != .idle ? state.animation : nil
        var step = WidgetStep(at: now, DayDecision(activity: state.activity ?? .idle,
                                                   reason: state.activity == nil ? .idle : .routine,
                                                   until: nil, wear: state.wear ?? [], mood: mood))
        // The island does not say why: no reason under the pet.
        step.quiet = true
        self.now = step
        // The island's state holds until it goes stale, at most an hour.
        nowUntil = min(staleDate ?? .distantFuture, now.addingTimeInterval(3600))
        if let packed = state.routine, let unpacked = WidgetRoutine.unpack(packed) {
            routine = unpacked.routine
            var o = DayOptions()
            o.routine = unpacked.on
            options = o
        }
        written = now
    }
}

/// One moment of the pet's day as the widget shows it.
struct WidgetStep: Codable, Hashable, Sendable {
    var at: Date
    var activity: DayActivity
    var reason: DayReason
    var mood: PetAnimationKind?
    var wear: [DayWear]
    /// From the island: the reason is not known, none is shown.
    var quiet: Bool? = nil

    init(at: Date, _ d: DayDecision) {
        self.at = at
        activity = d.activity
        reason = d.reason
        mood = d.mood
        wear = d.wear
    }

    var animation: PetAnimationKind { mood ?? activity.animation }

    func sameAs(_ other: WidgetStep) -> Bool {
        activity == other.activity && reason == other.reason && mood == other.mood && wear == other.wear
    }
}

/// The routine's times in a few numbers, for the Live Activity's state:
/// weekday wake, bed, lunch, weekend wake, bed, lunch, party nights, on.
enum WidgetRoutine {
    static func pack(_ r: DayRoutine, on: Bool) -> [Int] {
        [r.weekday.wake, r.weekday.bed, r.weekday.lunch, r.weekend.wake, r.weekend.bed, r.weekend.lunch,
         r.partyNights ? 1 : 0, on ? 1 : 0]
    }

    static func unpack(_ v: [Int]) -> (routine: DayRoutine, on: Bool)? {
        guard v.count == 8, v[0..<6].allSatisfy({ (0..<1440).contains($0) }) else { return nil }
        return (DayRoutine(weekday: .init(wake: v[0], bed: v[1], lunch: v[2]),
                           weekend: .init(wake: v[3], bed: v[4], lunch: v[5]), partyNights: v[6] == 1), v[7] == 1)
    }
}

enum WidgetPlan {
    /// The pet's day from `start` for `hours`: the app's decision while it
    /// holds (at most an hour for a signal), then the routine alone, one step
    /// per change (checked every 15 minutes), at most `limit` steps.
    static func steps(_ s: WidgetSnapshot, from start: Date, hours: Double = 24, limit: Int = 6) -> [WidgetStep] {
        guard let options = s.options, let routine = s.routine else {
            return [s.now.map { var n = $0; n.at = start; return n } ?? WidgetStep(at: start, idle)]
        }
        let holds = s.nowUntil ?? s.written.addingTimeInterval(3600)
        var steps: [WidgetStep] = []
        var t = start
        let end = start.addingTimeInterval(hours * 3600)
        while t < end, steps.count < limit {
            let step: WidgetStep
            if let now = s.now, t < holds {
                var held = now
                held.at = t
                step = held
            } else {
                let input = PetDayEngine.Input(now: t, options: options, routine: routine, weather: s.weather,
                                               birthdays: s.birthdays)
                step = WidgetStep(at: t, PetDayEngine.decide(input))
            }
            if steps.last.map({ !$0.sameAs(step) }) ?? true { steps.append(step) }
            // Next check: the end of the app's decision, or 15 minutes on.
            let next = t.addingTimeInterval(15 * 60)
            t = t < holds && holds < next ? holds : next
        }
        return steps
    }

    /// Today's diary at `date`: the app's entries, then the steps worked out since.
    static func diary(_ s: WidgetSnapshot, at date: Date, calendar: Calendar = .current) -> [DayDiary.Entry] {
        var entries = s.diary.filter { calendar.isDate($0.at, inSameDayAs: date) && $0.at <= date }
        for step in steps(s, from: s.written, hours: max(0, date.timeIntervalSince(s.written) / 3600), limit: 40)
        where step.at > s.written && step.at <= date && calendar.isDate(step.at, inSameDayAs: date) {
            if entries.last?.activity != step.activity {
                entries.append(DayDiary.Entry(at: step.at, activity: step.activity, reason: step.reason))
            }
        }
        return entries
    }

    private static let idle = DayDecision(activity: .idle, reason: .idle, until: nil, wear: [])
}
