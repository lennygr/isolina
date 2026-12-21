import Foundation
import Testing
@testable import PetCore

/// "The pet's day": priorities, routine, learning, festivities, weather, props.
@Suite("Pet day")
struct PetDayTests {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Rome")!
        return c
    }

    /// 2026-12-14 is a Monday.
    static func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func decide(_ now: Date, _ configure: (inout PetDayEngine.Input) -> Void = { _ in }) -> DayDecision {
        var input = PetDayEngine.Input(now: now, calendar: calendar)
        input.options.festivities = false
        configure(&input)
        return PetDayEngine.decide(input)
    }

    @Test func weekdayRoutine() {
        let expected: [(Int, Int, DayActivity)] = [
            (5, 0, .sleeping), (6, 45, .wakingUp), (8, 0, .breakfast), (10, 0, .working), (13, 30, .lunch),
            (16, 40, .snack), (18, 30, .workout), (19, 45, .cooking), (20, 15, .dinner), (22, 0, .relaxing),
            (23, 10, .reading), (23, 45, .sleeping),
        ]
        for (h, m, a) in expected {
            let d = Self.decide(Self.date(14, h, m))
            #expect(d.activity == a, "\(h):\(m)")
            #expect(d.reason == .routine)
        }
        // Tuesday: a walk instead of the workout.
        #expect(Self.decide(Self.date(15, 18, 30)).activity == .walking)
        // The slot's end.
        #expect(Self.decide(Self.date(14, 13, 30)).until == Self.date(14, 14, 0))
    }

    @Test func weekendRoutine() {
        // Saturday 19 December: the night out after Friday, then a late morning.
        #expect(Self.decide(Self.date(19, 1, 0)).activity == .party)
        #expect(Self.decide(Self.date(19, 4, 0)).activity == .sleeping)
        #expect(Self.decide(Self.date(19, 9, 45)).activity == .wakingUp)
        #expect(Self.decide(Self.date(19, 10, 15)).activity == .breakfast)
        #expect(Self.decide(Self.date(19, 11, 30)).activity == .shopping)
        #expect(Self.decide(Self.date(19, 15, 0)).activity == .nap)
        #expect(Self.decide(Self.date(19, 19, 15)).activity == .aperitif)
        #expect(Self.decide(Self.date(19, 21, 0)).activity == .dinner)
        // Monday night: no party.
        #expect(Self.decide(Self.date(14, 1, 0)).activity == .sleeping)
    }

    @Test func priorities() {
        let noon = Self.date(14, 10, 0)
        let manual = PetDayEngine.Manual(activity: .yoga, until: noon.addingTimeInterval(3600))
        let all = DaySignals(charging: true, headphones: true, workout: .running, focus: .sleep, motion: .walking,
                             place: .beach)
        var o = DayOptions()
        o.places = true; o.motion = true; o.focus = true; o.workouts = true
        func d(_ s: DaySignals, manual: PetDayEngine.Manual? = nil) -> DayDecision {
            Self.decide(noon) { $0.signals = s; $0.options = o; $0.options.festivities = false; $0.manual = manual }
        }
        #expect(d(all, manual: manual).activity == .yoga)
        #expect(d(all, manual: manual).until == manual.until)
        // A mood by hand: its animation, no activity object, for an hour.
        let mood = PetDayEngine.Manual(activity: .idle, until: noon.addingTimeInterval(3600), mood: .dance)
        #expect(d(all, manual: mood).animation == .dance && d(all, manual: mood).reason == .manual)
        #expect(d(all, manual: mood).activity == .idle && d(all, manual: mood).mood == .dance)
        #expect(d(all, manual: manual).mood == nil && d(all, manual: manual).animation == .stretch)
        // The manual choice is over after 1 hour.
        let expired = PetDayEngine.Manual(activity: .yoga, until: noon.addingTimeInterval(-1))
        // Sleep Focus while charging: it sleeps, with its bowl beside it.
        #expect(d(all, manual: expired).activity == .sleeping)
        #expect(d(all).reason == .focus(.sleep) && d(all).wear.contains(.bowl))
        var day = all
        day.focus = nil
        #expect(d(day).activity == .charging && d(day).reason == .charging && !d(day).wear.contains(.bowl))
        var s = all
        s.charging = false
        // Headphones alone: worn, no dancing; music: dancing.
        #expect(d(s).activity == .running && d(s).wear.contains(.headphones))
        s.music = true
        #expect(d(s).activity == .dancing && d(s).reason == .music && !d(s).wear.contains(.headphones))
        s.music = false
        s.headphones = false
        #expect(d(s).activity == .running && d(s).reason == .workout(.running))
        s.workout = nil
        #expect(d(s).activity == .sleeping && d(s).reason == .focus(.sleep))
        s.focus = nil
        #expect(d(s).activity == .walking)
        s.motion = nil
        #expect([.swimming, .sunbathing].contains(d(s).activity))
        s.place = .home
        #expect(d(s).activity == .working && d(s).reason == .routine)
        #expect(d(DaySignals(powerSaving: true)).activity == .powerSaving)
        #expect(d(DaySignals(batteryLow: true)).activity == .lowBattery)
        #expect(d(DaySignals(carPlay: true)).activity == .driving)
        // Switched off: ignored.
        o.reactions = false
        #expect(d(DaySignals(charging: true)).activity == .working)
    }

    /// At night, by the routine (no Focus), charging: asleep with the bowl.
    @Test func sleepsOnTheCharger() {
        let night = Self.date(14, 1, 0)
        let d = Self.decide(night) { $0.signals = DaySignals(charging: true); $0.options.festivities = false }
        #expect(d.activity == .sleeping && d.reason == .routine && d.wear.contains(.bowl))
        let noon = Self.decide(Self.date(14, 13, 0)) { $0.signals = DaySignals(charging: true) }
        #expect(noon.activity == .charging)
    }

    @Test func learnsTheRoutine() {
        var learner = DayLearner()
        // Two weeks of wake-ups at 7:30 on weekdays.
        for day in 1...12 {
            let date = Self.date(day, 12)
            guard !DayRoutine.isWeekend(Self.calendar.component(.weekday, from: date)) else { continue }
            learner.add(.init(day: date, kind: .wake, minute: 7 * 60 + 30), calendar: Self.calendar)
        }
        let routine = learner.routine(now: Self.date(14, 12), calendar: Self.calendar)
        #expect(routine.weekday.wake == 7 * 60 + 30)
        #expect(routine.weekend.wake == DayRoutine.standardWeekend.wake)
        let d = Self.decide(Self.date(14, 7, 0)) { $0.routine = routine }
        #expect(d.activity == .sleeping)
        #expect(Self.decide(Self.date(14, 7, 40)) { $0.routine = routine }.activity == .wakingUp)
        // Set by hand: wins.
        learner.manualWeekday = .init(wake: 5 * 60, bed: 22 * 60, lunch: 12 * 60)
        #expect(learner.routine(now: Self.date(14, 12), calendar: Self.calendar).weekday.wake == 5 * 60)
    }

    @Test func festivities() {
        let c = Self.calendar
        #expect(PetDayEngine.festivity(Self.date(10, 12), calendar: c, birthdays: []) == .santaHat)
        #expect(PetDayEngine.festivity(Self.date(31, 20), calendar: c, birthdays: []) == .partyHat)
        #expect(PetDayEngine.festivity(Self.date(5, 12, month: 1, year: 2027), calendar: c, birthdays: []) == .santaHat)
        #expect(PetDayEngine.festivity(Self.date(14, 12, month: 2, year: 2027), calendar: c, birthdays: []) == .hearts)
        #expect(PetDayEngine.festivity(Self.date(31, 12, month: 10), calendar: c, birthdays: []) == .witchHat)
        // Easter 2027: 28 March; Martedì grasso 9 February.
        #expect(PetDayEngine.festivity(Self.date(28, 12, month: 3, year: 2027), calendar: c, birthdays: []) == .bunnyEars)
        #expect(PetDayEngine.festivity(Self.date(9, 12, month: 2, year: 2027), calendar: c, birthdays: []) == .carnivalMask)
        #expect(PetDayEngine.festivity(Self.date(20, 12, month: 6), calendar: c, birthdays: []) == nil)
        #expect(PetDayEngine.festivity(Self.date(20, 12, month: 6), calendar: c,
                                       birthdays: [DateComponents(month: 6, day: 20)]) == .birthdayCrown)
    }

    @Test func weather() {
        func wear(_ w: DayWeather, at hour: Int = 12) -> [DayWear] {
            Self.decide(Self.date(14, hour, month: 6)) { $0.options.weather = true; $0.weather = w }.wear
        }
        #expect(wear(DayWeather(code: 61, temperature: 15)) == [.umbrella])
        #expect(wear(DayWeather(code: 0, temperature: 30, uvIndex: 8)) == [.sunglasses])
        #expect(wear(DayWeather(code: 3, temperature: 2)) == [.winterHat])
        #expect(Set(wear(DayWeather(code: 73, temperature: -1))) == [.snow, .winterHat])
        // Asleep: no umbrella.
        #expect(wear(DayWeather(code: 61, temperature: 15), at: 5) == [])
    }

    @Test func scheduledChanges() {
        let input = PetDayEngine.Input(now: Self.date(14, 12, 0), calendar: Self.calendar)
        let changes = PetDayEngine.routineChanges(input, until: Self.date(14, 17, 30))
        #expect(changes.map(\.activity) == [.lunch, .working, .snack, .working])
        #expect(changes.first?.start == Self.date(14, 13, 0))
    }

    @Test func diaryKeepsSevenDays() {
        var diary = DayDiary()
        let d = DayDecision(activity: .lunch, reason: .routine, until: nil, wear: [])
        diary.record(d, at: Self.date(1, 13))
        diary.record(d, at: Self.date(1, 13, 30))
        #expect(diary.entries.count == 1)
        diary.record(DayDecision(activity: .working, reason: .routine, until: nil, wear: []), at: Self.date(10, 14))
        #expect(diary.entries.map(\.activity) == [.working])
        #expect(diary.day(Self.date(10, 20), calendar: Self.calendar).count == 1)
    }

    /// Every activity and worn thing draws on every kind of pet, inside the frame.
    @Test(arguments: DayActivity.allCases)
    func propsDraw(activity: DayActivity) throws {
        let recipe = try #require(StarterPets.recipes.first?.recipe)
        let nuvola = try #require(BuiltInPets.artwork(id: BuiltInPets.nuvola.id))
        for art in [PetRig.artwork(recipe), nuvola] {
            let dressed = DayDressing.dress(art, activity: activity, wear: [])
            let before = art.clip(activity.animation).frames, after = dressed.clip(activity.animation).frames
            #expect(after.count == before.count)
            if activity.prop != nil {
                #expect(after != before, "\(activity) shows its \(String(describing: activity.prop))")
            }
            // Nothing to draw: the artwork as it was.
            #expect(dressed.palette.count == art.palette.count + (activity.prop == nil ? 0 : DayDressing.order.count))
        }
    }

    @Test(arguments: DayWear.allCases)
    func wearDraws(wear: DayWear) throws {
        let art = try #require(BuiltInPets.artwork(id: BuiltInPets.nuvola.id))
        let dressed = DayDressing.dress(art, activity: nil, wear: [wear])
        #expect(dressed.clip(.idle).frames != art.clip(.idle).frames, "\(wear)")
    }
}

/// 5b: marked places, MapKit categories, motion.
@Suite("Pet day places and motion")
struct PetDayPlacesTests {
    @Test func matchesMarkedPlaces() {
        let home = DayPlace(name: "Casa", kind: .home, latitude: 45.4642, longitude: 9.1900, radius: 100)
        let work = DayPlace(name: "Lavoro", kind: .work, latitude: 45.4780, longitude: 9.2270, radius: 150)
        // About 50 m from home.
        #expect(DayPlaces.match(latitude: 45.4646, longitude: 9.1902, in: [home, work])?.kind == .home)
        #expect(DayPlaces.match(latitude: 45.4700, longitude: 9.2000, in: [home, work]) == nil)
        #expect(abs(DayPlaces.distance(45.4642, 9.19, 45.4780, 9.227) - 3268) < 20)
    }

    @Test func mapCategories() {
        #expect(DayPlaces.kind(mapCategory: "MKPOICategoryBeach") == .beach)
        #expect(DayPlaces.kind(mapCategory: "MKPOICategoryNightlife") == .nightlife)
        #expect(DayPlaces.kind(mapCategory: "MKPOICategoryRestaurant") == .restaurant)
        #expect(DayPlaces.kind(mapCategory: "MKPOICategoryFitnessCenter") == .gym)
        #expect(DayPlaces.kind(mapCategory: "MKPOICategoryAirport") == .airport)
        #expect(DayPlaces.kind(mapCategory: "MKPOICategoryBank") == nil)
    }

    @Test func motion() {
        #expect(DayMotionSample(walking: true, confidence: 2).motion == .walking)
        #expect(DayMotionSample(running: true, confidence: 1).motion == .running)
        #expect(DayMotionSample(automotive: true, confidence: 2).motion == .automotive)
        #expect(DayMotionSample(walking: true, confidence: 0).motion == nil)
        #expect(DayMotionSample(stationary: true, confidence: 2).motion == nil)
    }

    @Test func learnsFromSleep() {
        let d = PetDayTests.date
        // Monday night 23:40 → Tuesday 7:10, woken for 20 minutes at 3:00.
        let pieces = [DateInterval(start: d(14, 23, 40, 12, 2026), end: d(15, 3, 0, 12, 2026)),
                      DateInterval(start: d(15, 3, 20, 12, 2026), end: d(15, 7, 10, 12, 2026)),
                      // A nap: too short.
                      DateInterval(start: d(15, 15, 0, 12, 2026), end: d(15, 15, 40, 12, 2026)),
                      // Tuesday night after midnight: 0:30 → 8:00.
                      DateInterval(start: d(16, 0, 30, 12, 2026), end: d(16, 8, 0, 12, 2026))]
        let o = DayLearner.sleepObservations(pieces, calendar: PetDayTests.calendar)
        #expect(o.count == 4)
        #expect(o.contains { $0.kind == .wake && $0.minute == 7 * 60 + 10 })
        #expect(o.contains { $0.kind == .bed && $0.minute == 23 * 60 + 40 })
        #expect(o.contains { $0.kind == .bed && $0.minute == 24 * 60 + 30 })
        #expect(o.contains { $0.kind == .wake && $0.minute == 8 * 60 })
        var learner = DayLearner()
        o.forEach { learner.add($0, calendar: PetDayTests.calendar) }
        let r = learner.routine(now: d(17, 12, 0, 12, 2026), calendar: PetDayTests.calendar)
        #expect(abs(r.weekday.wake - 455) <= 3)
    }

    @Test func placesAndMotionInTheEngine() {
        let at10 = PetDayTests.date(14, 10, 0)
        func with(_ s: DaySignals) -> DayDecision {
            PetDayTests.decide(at10) {
                $0.options.places = true
                $0.options.motion = true
                $0.signals = s
            }
        }
        #expect(with(DaySignals(place: .beach)).activity == .swimming)
        #expect(with(DaySignals(place: .beach)).reason == .place(.beach))
        #expect(with(DaySignals(place: .home)).reason == .routine)
        var mine = DaySignals(place: .custom)
        mine.placeActivity = .gardening
        #expect(with(mine).activity == .gardening)
        #expect(with(DaySignals(motion: .running, place: .work)).activity == .running)
        // Off: ignored.
        #expect(PetDayTests.decide(at10) { $0.signals = DaySignals(motion: .running) }.reason == .routine)
    }
}
