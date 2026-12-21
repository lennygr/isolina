import AVFoundation
import BackgroundTasks
import CoreLocation
import Foundation
import Observation
import PetCore
import UIKit

/// "The pet's day" in the app: reads the phone's signals, asks `PetDayEngine`
/// what the pet does, keeps the diary and what it learned, and tells the
/// Live Activity. Everything stays on the phone (UserDefaults).
@MainActor @Observable
final class DayController {
    static let shared = DayController()
    /// `BGAppRefreshTask` (Info.plist `BGTaskSchedulerPermittedIdentifiers`).
    static let refreshTaskID = "com.leonardo.isolina.day"

    /// Off in UI tests (CI): they choose the animation themselves.
    /// UI tests turn it off (`uiTestAutoStart`) unless they ask for it (`uiTestDayActive`).
    static var isActive: Bool {
        !UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestAutoStart)
            || UserDefaults.standard.bool(forKey: "uiTestDayActive")
    }

    struct Saved: Codable {
        var options = DayOptions()
        var learner = DayLearner()
        var manual: PetDayEngine.Manual?
        var diary = DayDiary()
        var weather: DayWeather?
        var weatherAt: Date?
        var birthday: DateComponents?
        var chargingSince: Date?
        var places: [DayPlace]?
        var focus: DaySignals.Focus?
        var focusSince: Date?
    }

    private(set) var decision = DayDecision(activity: .idle, reason: .idle, until: nil, wear: [])
    private(set) var signals = DaySignals()
    private var saved = Saved()
    @ObservationIgnored private var observing = false
    @ObservationIgnored private let location = DayLocation()
    @ObservationIgnored private let whereNow = DayWhere()
    @ObservationIgnored private let motion = DayMotion()
    @ObservationIgnored private let health = DayHealth()
    private static let key = "day.state"

    var options: DayOptions {
        get { saved.options }
        set {
            let weatherOn = newValue.weather && !saved.options.weather
            saved.options = newValue
            save()
            startSensors()
            refresh()
            if weatherOn { Task { await updateWeather(force: true) } }
        }
    }

    var manual: PetDayEngine.Manual? { saved.manual.flatMap { $0.until > Date() ? $0 : nil } }
    var diary: DayDiary { saved.diary }
    var weather: DayWeather? { saved.weather }
    var routine: DayRoutine { saved.learner.routine(now: Date()) }
    var learner: DayLearner { saved.learner }
    var birthday: DateComponents? {
        get { saved.birthday }
        set {
            saved.birthday = newValue
            save()
            refresh()
        }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let loaded = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = loaded
        }
        decision = PetDayEngine.decide(input(at: Date()))
        whereNow.onChange = { DayController.shared.refresh() }
        motion.onChange = { DayController.shared.refresh() }
        health.onChange = { DayController.shared.refresh() }
        health.onSleep = { DayController.shared.learnSleep($0) }
        // Launched by iOS for a place (region, visit): the manager must exist.
        if Self.isActive { startSensors() }
    }

    /// "My places".
    var places: [DayPlace] {
        get { saved.places ?? [] }
        set {
            saved.places = newValue
            save()
            startSensors()
        }
    }

    var placesStatus: CLAuthorizationStatus { whereNow.status }
    var placesAccuracyReduced: Bool { whereNow.accuracy == .reducedAccuracy }
    var motionAllowed: Bool { DayMotion.status != .denied && DayMotion.status != .restricted }
    var motionAvailable: Bool { DayMotion.isAvailable }

    /// Places and Motion follow their switches (permissions asked only here).
    func startSensors() {
        if saved.options.places { whereNow.start(saved.places ?? []) } else { whereNow.stop() }
        if saved.options.motion, foreground { motion.start() } else { motion.stop() }
        if saved.options.workouts {
            Task {
                await health.start()
                healthFailed = health.failed
            }
        } else {
            health.stop()
        }
    }

    var healthAvailable: Bool { DayHealth.isAvailable }
    /// Health refused (e.g. the app installed without the HealthKit capability).
    private(set) var healthFailed = false
    var focus: DaySignals.Focus? { saved.options.focus ? saved.focus : nil }

    /// From the Focus filter (nil: the Focus ended). A night with the Sleep
    /// Focus teaches bedtime and wake-up.
    func setFocus(_ focus: DaySignals.Focus?) {
        let now = Date()
        if saved.focus == .sleep, focus != .sleep, let since = saved.focusSince {
            learnSleep([DateInterval(start: since, end: max(since, now))])
        }
        if focus != saved.focus { saved.focusSince = now }
        saved.focus = focus
        save()
        refresh(force: true)
    }

    /// Nights of sleep (Health, Sleep Focus) → "My routine".
    func learnSleep(_ periods: [DateInterval]) {
        let found = DayLearner.sleepObservations(periods)
        guard !found.isEmpty else { return }
        found.forEach { saved.learner.add($0) }
        save()
    }

    /// A backup's parts (nil: kept as they are).
    func restore(options: DayOptions?, routine: DayLearner?, places: [DayPlace]?, diary: DayDiary?) {
        if let routine { saved.learner = routine }
        if let diary { saved.diary = diary }
        if let places { saved.places = places }
        if let options { saved.options = options }
        save()
        guard options != nil || places != nil || routine != nil else { return }
        if Self.isActive { startSensors() }
        refresh()
    }

    /// Health woke the app: a new workout.
    func healthChanged() async {
        await health.update()
        refresh()
    }

    /// App open: live motion. In the background iOS stops it anyway.
    @ObservationIgnored private var foreground = false

    /// While the app is open: music every 5 s, the decision every 30 s (the clock).
    @ObservationIgnored private var liveTask: Task<Void, Never>?
    /// When other music was last heard: it counts for 30 s more.
    @ObservationIgnored private var musicHeard: Date?

    func appBecameActive() {
        foreground = true
        startSensors()
        refresh()
        liveTask?.cancel()
        liveTask = Task { @MainActor [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard let self, !Task.isCancelled else { return }
                tick += 1
                let music = self.musicPlaying()
                if music != self.signals.music || tick % 6 == 0 { self.refresh() }
            }
        }
    }

    /// Other apps' music, without ever interrupting it (ambient, mixed).
    private func musicPlaying() -> Bool {
        let now = Date()
        if AVAudioSession.sharedInstance().isOtherAudioPlaying { musicHeard = now }
        return musicHeard.map { now.timeIntervalSince($0) < 30 } ?? false
    }

    func appWentToBackground() {
        liveTask?.cancel()
        liveTask = nil
        foreground = false
        motion.stop()
        scheduleBackgroundRefresh()
    }

    // MARK: Actions

    /// Chosen by hand in "What is Nuvola doing?": for 1 hour (nil: automatic).
    func choose(_ activity: DayActivity?) {
        saved.manual = activity.map { PetDayEngine.Manual(activity: $0, until: Date().addingTimeInterval(PetDayEngine.Manual.duration)) }
        save()
        refresh(force: true)
    }

    /// "Mood": one of the 11 animations by hand, for an hour.
    func choose(mood: PetAnimationKind) {
        saved.manual = PetDayEngine.Manual(activity: .idle, until: Date().addingTimeInterval(PetDayEngine.Manual.duration),
                                           mood: mood)
        save()
        refresh(force: true)
    }

    /// "My routine": times set by hand (nil: learned again).
    func setRoutine(weekday: DayRoutine.Times?, weekend: DayRoutine.Times?) {
        saved.learner.manualWeekday = weekday
        saved.learner.manualWeekend = weekend
        save()
        refresh(force: true)
    }

    /// "Start over": forgets what was learned and set by hand.
    func resetRoutine() {
        saved.learner = DayLearner()
        save()
        refresh(force: true)
    }

    /// Reads the signals again and, if the pet does something else, tells the island.
    func refresh(force: Bool = false) {
        startObserving()
        readSignals()
        let now = Date()
        let next = PetDayEngine.decide(input(at: now))
        guard next != decision || force else {
            // Woken all the same (Focus, place, reactions): no pet piles up.
            if Self.isActive { Task { await PetActivityController.shared.tidy(keepScheduled: true) } }
            return
        }
        decision = next
        saved.diary.record(next, at: now)
        save()
        WidgetFeed.publish()
        guard Self.isActive else { return }
        Task { await PetActivityController.shared.dayChanged() }
    }

    /// Woken in the background (app refresh): weather, decision, island, next wake-up.
    func backgroundRefresh() async {
        await updateWeather(force: false)
        if saved.options.motion { await motion.recent() }
        whereNow.check()
        if saved.options.workouts { await health.update() }
        refresh(force: true)
        scheduleBackgroundRefresh()
    }

    /// The engine's input at `date` (signals as they are now).
    func input(at date: Date) -> PetDayEngine.Input {
        var birthdays: [DateComponents] = []
        if let b = saved.birthday { birthdays.append(b) }
        let petID = AppSettings.current.petID
        if let pet = PetLibraryStore.shared.library.custom.first(where: { $0.id == petID }) {
            birthdays.append(Calendar.current.dateComponents([.month, .day], from: pet.created))
        }
        return PetDayEngine.Input(now: date, options: saved.options, signals: signals,
                                  routine: saved.learner.routine(now: date), manual: manual, weather: saved.weather,
                                  birthdays: birthdays)
    }

    /// The decision at a future `date` from the routine alone (no signals, no
    /// manual choice): for the Live Activities scheduled ahead.
    func planned(at date: Date) -> DayDecision {
        var i = input(at: date)
        i.signals = DaySignals()
        i.manual = nil
        return PetDayEngine.decide(i)
    }

    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        let routineEnd = PetDayEngine.routineNow(input(at: Date())).until
        request.earliestBeginDate = min(routineEnd ?? .distantFuture, Date().addingTimeInterval(3600))
        try? BGTaskScheduler.shared.submit(request)
    }

    // MARK: Signals

    private func startObserving() {
        guard !observing else { return }
        observing = true
        UIDevice.current.isBatteryMonitoringEnabled = true
        // Ambient always mixes: it never interrupts the music it listens for.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        let center = NotificationCenter.default
        let names: [Notification.Name] = [UIDevice.batteryStateDidChangeNotification,
                                          UIDevice.batteryLevelDidChangeNotification,
                                          .NSProcessInfoPowerStateDidChange, AVAudioSession.routeChangeNotification,
                                          AVAudioSession.silenceSecondaryAudioHintNotification]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in DayController.shared.refresh() }
            }
        }
    }

    private func readSignals() {
        let device = UIDevice.current
        let charging = device.batteryState == .charging || device.batteryState == .full
        let level = device.batteryLevel
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType)
        var s = signals
        s.charging = charging
        s.batteryLow = !charging && level >= 0 && level < 0.2
        s.powerSaving = ProcessInfo.processInfo.isLowPowerModeEnabled
        s.headphones = outputs.contains { [AVAudioSession.Port.headphones, .bluetoothA2DP].contains($0) }
        s.carPlay = outputs.contains(.carAudio)
        s.music = musicPlaying()
        s.place = saved.options.places ? whereNow.place : nil
        s.placeActivity = saved.options.places ? whereNow.placeActivity : nil
        s.motion = saved.options.motion ? motion.current : nil
        s.focus = focus
        s.workout = saved.options.workouts && (health.workoutUntil ?? .distantPast) > Date() ? health.workout : nil
        if s.charging != signals.charging { learnFromCharging(started: s.charging) }
        signals = s
    }

    /// Plugged in at night: bedtime; unplugged in the morning after a night
    /// on the charger: wake-up. One of each per day.
    private func learnFromCharging(started: Bool) {
        let cal = Calendar.current, now = Date()
        let hour = cal.component(.hour, from: now), minute = hour * 60 + cal.component(.minute, from: now)
        if started {
            saved.chargingSince = now
            if hour >= 21 || hour < 3 {
                let day = hour < 3 ? cal.date(byAdding: .day, value: -1, to: now) ?? now : now
                let m = hour < 3 ? minute + 24 * 60 : minute
                if !saved.learner.observations.contains(where: { $0.kind == .bed && cal.isDate($0.day, inSameDayAs: day) }) {
                    saved.learner.add(.init(day: day, kind: .bed, minute: m))
                }
            }
        } else {
            if let since = saved.chargingSince, now.timeIntervalSince(since) > 4 * 3600, (4..<12).contains(hour),
               !saved.learner.observations.contains(where: { $0.kind == .wake && cal.isDate($0.day, inSameDayAs: now) }) {
                saved.learner.add(.init(day: now, kind: .wake, minute: minute))
            }
            saved.chargingSince = nil
        }
        save()
    }

    // MARK: Weather (Open-Meteo, approximate position)

    func updateWeather(force: Bool) async {
        guard saved.options.weather else { return }
        if !force, let at = saved.weatherAt, Date().timeIntervalSince(at) < 3600 { return }
        guard let place = await location.approximate() else { return }
        // Two decimals (about 1 km): enough for the weather.
        let lat = (place.latitude * 100).rounded() / 100, lon = (place.longitude * 100).rounded() / 100
        var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        url.queryItems = [URLQueryItem(name: "latitude", value: "\(lat)"), URLQueryItem(name: "longitude", value: "\(lon)"),
                          URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day,uv_index")]
        struct Reply: Decodable {
            struct Current: Decodable {
                var temperature_2m: Double
                var weather_code: Int
                var is_day: Int
                var uv_index: Double?
            }
            var current: Current
        }
        guard let u = url.url, let fetched = try? await URLSession.shared.data(from: u),
              let reply = try? JSONDecoder().decode(Reply.self, from: fetched.0) else { return }
        let c = reply.current
        saved.weather = DayWeather(code: c.weather_code, temperature: c.temperature_2m, isDay: c.is_day == 1,
                                   uvIndex: c.uv_index ?? 0)
        saved.weatherAt = Date()
        save()
        refresh()
    }

    var locationStatus: CLAuthorizationStatus { location.status }

    private func save() {
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

/// One approximate position for the weather, asked only when Weather is on.
@MainActor
final class DayLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocationCoordinate2D?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    var status: CLAuthorizationStatus { manager.authorizationStatus }

    func approximate() async -> CLLocationCoordinate2D? {
        if let last = manager.location, Date().timeIntervalSince(last.timestamp) < 3 * 3600 { return last.coordinate }
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        guard manager.authorizationStatus != .denied, manager.authorizationStatus != .restricted else { return nil }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            manager.requestLocation()
        }
    }

    private func finish(_ value: CLLocationCoordinate2D?) {
        let all = waiting
        waiting = []
        all.forEach { $0.resume(returning: value) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let c = locations.last?.coordinate
        Task { @MainActor in self.finish(c) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                if !self.waiting.isEmpty { self.manager.requestLocation() }
            } else if status == .denied || status == .restricted {
                self.finish(nil)
            }
        }
    }
}
