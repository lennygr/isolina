import Foundation

/// Why the pet is doing what it does ("Has lunch: it's lunchtime").
public enum DayReason: Hashable, Sendable, Codable {
    case manual
    case charging, lowBattery, powerSaving, headphones, carPlay, music
    case workout(DaySignals.Workout)
    case focus(DaySignals.Focus)
    case motion(DaySignals.Motion)
    case place(DaySignals.Place)
    case routine
    case idle
}

public struct DayDecision: Hashable, Sendable {
    public var activity: DayActivity
    public var reason: DayReason
    /// When it changes by itself (manual choice, routine slot); nil: when a signal changes.
    public var until: Date?
    public var wear: [DayWear]
    /// A mood chosen by hand ("Mood": one of the 11 animations) instead of an activity.
    public var mood: PetAnimationKind?

    public init(activity: DayActivity, reason: DayReason, until: Date?, wear: [DayWear],
                mood: PetAnimationKind? = nil) {
        self.activity = activity
        self.reason = reason
        self.until = until
        self.wear = wear
        self.mood = mood
    }

    /// The pose: the mood chosen by hand, else the activity's.
    public var animation: PetAnimationKind { mood ?? activity.animation }
}

/// "The pet's day": what the pet does now, from the strongest reason down:
/// 1. the choice made by hand in "What is Nuvola doing?" (1 hour);
/// 2. the phone's reactions (charging, low battery, Low Power Mode,
///    headphones, CarPlay);
/// 3. strong signals (workout, Focus, motion, place);
/// 4. the routine by the clock, learned;
/// 5. idle.
/// Weather and festivities add worn things to any activity. A pure function.
public enum PetDayEngine {
    public struct Manual: Hashable, Sendable, Codable {
        public var activity: DayActivity
        public var until: Date
        /// One of the 11 animations chosen in "Mood" (the activity is then idle).
        public var mood: PetAnimationKind?

        public init(activity: DayActivity, until: Date, mood: PetAnimationKind? = nil) {
            self.activity = activity
            self.until = until
            self.mood = mood
        }

        public static let duration: TimeInterval = 3600
    }

    public struct Input: Sendable {
        public var now: Date
        public var calendar: Calendar
        public var options: DayOptions
        public var signals: DaySignals
        public var routine: DayRoutine
        public var manual: Manual?
        public var weather: DayWeather?
        /// Month and day of the person's and the pet's birthdays.
        public var birthdays: [DateComponents]

        public init(now: Date, calendar: Calendar = .current, options: DayOptions = DayOptions(),
                    signals: DaySignals = DaySignals(), routine: DayRoutine = .standard, manual: Manual? = nil,
                    weather: DayWeather? = nil, birthdays: [DateComponents] = []) {
            self.now = now
            self.calendar = calendar
            self.options = options
            self.signals = signals
            self.routine = routine
            self.manual = manual
            self.weather = weather
            self.birthdays = birthdays
        }
    }

    public static func decide(_ input: Input) -> DayDecision {
        let (activity, reason, until) = choose(input)
        let mood = reason == .manual ? input.manual?.mood : nil
        return DayDecision(activity: activity, reason: reason, until: until, wear: wear(input, activity: activity),
                           mood: mood)
    }

    static func choose(_ input: Input) -> (DayActivity, DayReason, Date?) {
        let now = input.now, o = input.options, s = input.signals
        if let manual = input.manual, manual.until > now { return (manual.activity, .manual, manual.until) }
        let clock = routineNow(input)
        // Sleep wins over charging: at bedtime it sleeps (with its bowl by it, see `wear`).
        if o.reactions && s.charging, let night = bedtime(input, routine: clock) { return night }
        if o.reactions {
            if s.charging { return (.charging, .charging, nil) }
            if s.batteryLow { return (.lowBattery, .lowBattery, nil) }
            if s.powerSaving { return (.powerSaving, .powerSaving, nil) }
            // Headphones alone are worn (`wear`): it dances only to music.
            if s.music { return (.dancing, .music, nil) }
            if s.carPlay { return (.driving, .carPlay, nil) }
        }
        if o.workouts, let w = s.workout {
            let a: DayActivity = switch w {
            case .running: .running
            case .cycling: .cycling
            case .swimming: .swimming
            case .yoga: .yoga
            case .other: .workout
            }
            return (a, .workout(w), nil)
        }
        if o.focus, let f = s.focus, let a = o.focusMap[f] { return (a, .focus(f), nil) }
        if o.motion, let m = s.motion {
            let a: DayActivity = switch m {
            case .walking: .walking
            case .running: .running
            case .cycling: .cycling
            case .automotive: .driving
            }
            return (a, .motion(m), nil)
        }
        if o.places, let p = s.place, let a = activity(at: p, input: input, routine: clock.activity) {
            return (a, .place(p), nil)
        }
        if o.routine { return (clock.activity, .routine, clock.until) }
        return (.idle, .idle, nil)
    }

    /// Bedtime: the Sleep Focus, or the routine's sleeping slot.
    static func bedtime(_ input: Input, routine: (activity: DayActivity, until: Date?)) -> (DayActivity, DayReason, Date?)? {
        if input.options.focus, input.signals.focus == .sleep { return (.sleeping, .focus(.sleep), nil) }
        if input.options.routine, routine.activity == .sleeping { return (.sleeping, .routine, routine.until) }
        return nil
    }

    /// The routine's activity now and when its slot ends.
    public static func routineNow(_ input: Input) -> (activity: DayActivity, until: Date?) {
        let cal = input.calendar
        let weekday = cal.component(.weekday, from: input.now)
        let minute = cal.component(.hour, from: input.now) * 60 + cal.component(.minute, from: input.now)
        let found = input.routine.activity(weekday: weekday, minute: minute)
        let midnight = cal.startOfDay(for: input.now)
        let end = found.until.flatMap { cal.date(byAdding: .minute, value: $0, to: midnight) }
            ?? cal.date(byAdding: .day, value: 1, to: midnight)
        return (found.activity, end)
    }

    /// What one does in a place, by the hour (home: the routine).
    static func activity(at place: DaySignals.Place, input: Input, routine: DayActivity) -> DayActivity? {
        let hour = input.calendar.component(.hour, from: input.now)
        let meals: Set<DayActivity> = [.breakfast, .lunch, .snack, .dinner, .aperitif]
        switch place {
        case .home: return nil
        case .custom: return input.signals.placeActivity
        case .work: return meals.contains(routine) ? routine : .working
        case .school: return meals.contains(routine) ? routine : .studying
        case .gym: return .workout
        case .beach:
            if input.weather?.isRain == true { return .walking }
            return hour % 2 == 0 ? .swimming : .sunbathing
        case .shop: return .shopping
        case .nightlife: return .party
        case .restaurant:
            switch hour {
            case 6..<11: return .breakfast
            case 11..<16: return .lunch
            case 17..<20: return .aperitif
            case 20..<24: return .dinner
            default: return .snack
            }
        case .cafe:
            switch hour {
            case 5..<11: return .breakfast
            case 17..<21: return .aperitif
            default: return .snack
            }
        case .station: return .train
        case .airport: return .plane
        case .park: return (12..<14).contains(hour) ? .picnic : .walking
        }
    }

    // MARK: Worn things

    static func wear(_ input: Input, activity: DayActivity) -> [DayWear] {
        var out: [DayWear] = []
        let costume = input.options.festivities ? festivity(input.now, calendar: input.calendar,
                                                            birthdays: input.birthdays) : nil
        if let costume { out.append(costume) }
        let s = input.signals
        // Headphones without music: worn, whatever it does.
        if s.headphones && activity.prop != .headphones { out.append(.headphones) }
        // Charging while asleep: its bowl beside it.
        if s.charging && input.options.reactions && activity == .sleeping { out.append(.bowl) }
        if input.options.weather, let w = input.weather {
            let hat = costume.map { [.santaHat, .partyHat, .bunnyEars, .witchHat, .birthdayCrown].contains($0) } ?? false
            if w.isSnow { out.append(.snow) }
            if (w.isSnow || w.temperature < 5) && !hat { out.append(.winterHat) }
            if w.isRain && ![.sleeping, .nap, .swimming].contains(activity) { out.append(.umbrella) }
            if w.isStrongSun && costume != .carnivalMask && activity.animation != .sleep { out.append(.sunglasses) }
        }
        return out
    }

    /// The costume of the day: Christmas (8 Dec-6 Jan), New Year's Eve,
    /// Carnival, Valentine's Day, Easter, Halloween, birthdays.
    public static func festivity(_ date: Date, calendar: Calendar, birthdays: [DateComponents]) -> DayWear? {
        let c = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        guard let year = c.year, let month = c.month, let day = c.day, let hour = c.hour else { return nil }
        if birthdays.contains(where: { $0.month == month && $0.day == day }) { return .birthdayCrown }
        if (month == 12 && day == 31 && hour >= 18) || (month == 1 && day == 1) { return .partyHat }
        if (month == 12 && day >= 8) || (month == 1 && day <= 6) { return .santaHat }
        if month == 2 && day == 14 { return .hearts }
        if month == 10 && day == 31 { return .witchHat }
        if let easter = easter(year: year, calendar: calendar) {
            let today = calendar.startOfDay(for: date)
            let days = calendar.dateComponents([.day], from: easter, to: today).day ?? 0
            if days == 0 || days == 1 { return .bunnyEars }
            // Carnival: from Giovedì grasso to Martedì grasso.
            if (-52 ... -47).contains(days) { return .carnivalMask }
        }
        return nil
    }

    /// Easter Sunday (Gregorian, Meeus/Jones/Butcher).
    public static func easter(year: Int, calendar: Calendar) -> Date? {
        let a = year % 19, b = year / 100, c = year % 100, d = b / 4, e = b % 4
        let f = (b + 8) / 25, g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31, day = (h + l - 7 * m + 114) % 31 + 1
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    /// The routine's changes from `now` to `until` (for the Live Activities
    /// scheduled ahead): each start with its activity.
    public static func routineChanges(_ input: Input, until end: Date) -> [(start: Date, activity: DayActivity)] {
        var out: [(start: Date, activity: DayActivity)] = []
        var t = input.now
        var last = routineNow(input).activity
        while let next = routineNow(Input(now: t, calendar: input.calendar, routine: input.routine)).until, next <= end {
            let a = routineNow(Input(now: next, calendar: input.calendar, routine: input.routine)).activity
            if a != last { out.append((start: next, activity: a)) }
            last = a
            t = next
        }
        return out
    }
}
