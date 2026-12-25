import ActivityKit
import Foundation
import Observation
import PetCore
import UIKit

/// Owns the pet's Live Activity: start, stop, animation changes and the 8 hour
/// limit (scheduled successor, foreground refresh, wake notification).
@MainActor @Observable
final class PetActivityController {
    static let shared = PetActivityController()

    private(set) var activities: [PetActivitySnapshot] = []
    private(set) var activitiesEnabled = true
    private(set) var appGroupID: String?
    private(set) var lastError: String?
    private(set) var stateVersion = 0
    /// Diagnostics: what the app found at its last openings (newest first).
    private(set) var openings = OpeningCheck.load()

    private enum Key {
        static let wantsIsland = "state.wantsIsland"
        static let lastStart = "state.lastStart"
        static let chainStart = "state.chainStart"
        static let successorAt = "state.successorAt"
        static let currentID = "state.currentID"
        /// Live Activities scheduled for the routine's changes: id -> start.
        static let dayScheduled = "state.dayScheduled"
        /// The most activities iOS accepted (measured on this phone).
        static let measuredLimit = "state.activityLimit"
    }

    /// The limit of open + scheduled activities: measured, or assumed.
    var activityLimit: Int { LiveActivityBudget.limit(measured: measuredLimit) }
    var measuredLimit: Int? {
        _ = stateVersion
        let v = defaults.integer(forKey: Key.measuredLimit)
        return v > 0 ? v : nil
    }

    /// The friendly message when iOS refuses (never the technical error).
    static let laterMessage = String(localized: "The island will update the next time you open the app.")

    private var defaults: UserDefaults { .standard }

    /// The activity in the island (if several, the one started last).
    var current: PetActivitySnapshot? {
        let live = activities.filter { $0.state == .active || $0.state == .stale }
        let id = defaults.string(forKey: Key.currentID)
        return live.first { $0.id == id } ?? live.first
    }

    /// The successor waiting for its scheduled start.
    var pending: PetActivitySnapshot? { activities.first { $0.state == .pending } }

    /// Whether the user wants the pet in the island (false after "bring home").
    var wantsIsland: Bool { defaults.bool(forKey: Key.wantsIsland) }

    /// When iOS will end the current activity.
    var islandUntil: Date? {
        _ = stateVersion
        guard current != nil, let start = defaults.object(forKey: Key.lastStart) as? Date else { return nil }
        return LiveActivityPolicy.expiry(of: start)
    }

    /// When the scheduled successor starts.
    var returnsAt: Date? {
        _ = stateVersion
        guard pending != nil else { return nil }
        return defaults.object(forKey: Key.successorAt) as? Date
    }

    /// Start of the "together" timer.
    var togetherSince: Date? {
        _ = stateVersion
        guard current != nil else { return nil }
        return defaults.object(forKey: Key.chainStart) as? Date
    }

    func refresh() {
        activities = ActivityService.snapshots()
        activitiesEnabled = ActivityService.isEnabled
        appGroupID = AppGroup.container(writable: true)?.id
        stateVersion += 1
    }

    // MARK: - Actions

    func start(animation: PetAnimationKind = .idle) async {
        refresh()
        guard activitiesEnabled else {
            lastError = String(localized: "Live Activities are off for Isolina: turn them on in Settings.")
            return
        }
        let settings = AppSettings.current
        let pet = activePet
        let now = Date()
        let chainStart = current != nil ? (defaults.object(forKey: Key.chainStart) as? Date ?? now) : now
        let attributes = makeAttributes(pet: pet, settings: settings, startedAt: chainStart)
        let state = makeState(animation: animation, epoch: now)
        // Room first: only the live pet stays (ended once the new one is up).
        await endPlanned(LiveActivityBudget.beforeRequest(items))
        let previous = Set(activities.map(\.id))
        do {
            let id = try await requestOnceMore(attributes: attributes, state: state)
            defaults.set(id, forKey: Key.currentID)
            defaults.set(now, forKey: Key.lastStart)
            defaults.set(chainStart, forKey: Key.chainStart)
            defaults.set(true, forKey: Key.wantsIsland)
            lastError = nil
            // The new activity is up: remove the old one and its scheduled successor.
            if !previous.isEmpty { await ActivityService.end(ids: previous) }
            await scheduleFollowUps(after: now, attributes: attributes, state: state, petName: pet.name,
                                    settings: settings)
        } catch {
            // Still refused: the pet already in the island takes the new state.
            if let current {
                await ActivityService.update(id: current.id, state: state)
                lastError = nil
            } else {
                lastError = Self.laterMessage
            }
        }
        refresh()
    }

    /// `request`, and if iOS says there are too many: note the limit, end
    /// everything but the live pet, and try once more.
    private func requestOnceMore(attributes: PetActivityAttributes,
                                 state: PetActivityAttributes.ContentState) async throws -> String {
        do {
            return try ActivityService.request(attributes: attributes, state: state)
        } catch let error where ActivityService.isTooMany(error) {
            noteLimit()
            let keep = newestLive(activities.filter { $0.state == .active || $0.state == .stale })?.id
            let others = Set(activities.map(\.id)).subtracting(keep.map { [$0] } ?? [])
            await endPlanned(others)
            return try ActivityService.request(attributes: attributes, state: state)
        }
    }

    /// iOS refused: as many as are open now is its limit on this phone.
    private func noteLimit() {
        let open = ActivityService.snapshots().filter { $0.state != .ended && $0.state != .dismissed }.count
        guard open > 0 else { return }
        let old = defaults.integer(forKey: Key.measuredLimit)
        defaults.set(old > 0 ? min(old, open) : open, forKey: Key.measuredLimit)
        stateVersion += 1
    }

    /// Diagnostics: schedules far-off activities until iOS refuses, then ends
    /// them. Returns the limit (open + scheduled), or nil if it could not tell.
    func measureLimit() async -> Int? {
        refresh()
        let pet = activePet, settings = AppSettings.current
        let attributes = makeAttributes(pet: pet, settings: settings, startedAt: Date())
        let at = Date().addingTimeInterval(20 * 86_400)
        var state = makeState(animation: .idle, epoch: at)
        state.activity = nil
        let alert = AlertConfiguration(title: "Isolina", body: "Test", sound: .default)
        var made: Set<String> = []
        var found: Int?
        for _ in 0..<20 {
            do {
                made.insert(try ActivityService.schedule(attributes: attributes, state: state, at: at, alert: alert))
            } catch {
                if ActivityService.isTooMany(error) {
                    found = ActivityService.snapshots().filter { $0.state != .ended && $0.state != .dismissed }.count
                }
                break
            }
        }
        await ActivityService.end(ids: made)
        if let found { defaults.set(found, forKey: Key.measuredLimit) }
        refresh()
        return found
    }

    /// The activities as the budget sees them.
    private var items: [LiveActivityBudget.Item] {
        let days = defaults.dictionary(forKey: Key.dayScheduled) as? [String: Date] ?? [:]
        let currentID = defaults.string(forKey: Key.currentID)
        let lastStart = defaults.object(forKey: Key.lastStart) as? Date ?? .distantPast
        let successorAt = defaults.object(forKey: Key.successorAt) as? Date ?? .distantFuture
        return activities.map { a in
            let state: LiveActivityBudget.Item.State = switch a.state {
            case .pending: .pending
            case .active, .stale: .active
            default: .ended
            }
            if let start = days[a.id] { return .init(id: a.id, kind: .day, state: state, start: start) }
            if a.state == .pending { return .init(id: a.id, kind: .successor, state: state, start: successorAt) }
            return .init(id: a.id, kind: .main, state: state, start: a.id == currentID ? lastStart : .distantPast)
        }
    }

    /// Ends `ids` and forgets them.
    private func endPlanned(_ ids: Set<String>) async {
        guard !ids.isEmpty else { return }
        await ActivityService.end(ids: ids)
        var days = defaults.dictionary(forKey: Key.dayScheduled) as? [String: Date] ?? [:]
        for id in ids { days[id] = nil }
        defaults.set(days, forKey: Key.dayScheduled)
        refresh()
    }

    /// At every wake (foreground, Focus, places, Health, background refresh):
    /// ended ones and all live ones but the newest go, the scheduled routine
    /// changes too (planned again by `scheduleDay`).
    func tidy(keepScheduled: Bool = false) async {
        refresh()
        let live = activities.filter { $0.state == .active || $0.state == .stale }
        if let keep = newestLive(live) { defaults.set(keep.id, forKey: Key.currentID) }
        await endPlanned(LiveActivityBudget.tidy(items, keepScheduled: keepScheduled))
    }

    func stop() async {
        defaults.set(false, forKey: Key.wantsIsland)
        defaults.removeObject(forKey: Key.successorAt)
        await ActivityService.end(ids: nil)
        WakeNotification.cancel()
        lastError = nil
        refresh()
    }

    func setAnimation(_ kind: PetAnimationKind) async {
        guard let current else { return }
        await ActivityService.update(id: current.id, state: makeState(animation: kind, epoch: Date()))
        refresh()
    }

    /// "The pet's day" changed activity: the island follows, and the changes
    /// planned for the next hours are scheduled again.
    func dayChanged() async {
        await tidy()
        guard let current else { return }
        await ActivityService.update(id: current.id, state: makeState(animation: current.animation, epoch: Date()))
        await scheduleDay()
        refresh()
    }

    /// The active pet changed (or its style): the island switches at once,
    /// with an update instead of a new activity.
    func petChanged() async {
        WidgetFeed.publish()
        refresh()
        guard let current else { return }
        let state = makeState(animation: current.animation, epoch: Date())
        await ActivityService.update(id: current.id, state: state)
        // The scheduled successor carries the pet too: schedule it again.
        if let pending, let lastStart = defaults.object(forKey: Key.lastStart) as? Date {
            await ActivityService.end(ids: [pending.id])
            let settings = AppSettings.current
            let chainStart = defaults.object(forKey: Key.chainStart) as? Date ?? lastStart
            let attributes = makeAttributes(pet: activePet, settings: settings, startedAt: chainStart)
            await scheduleFollowUps(after: lastStart, attributes: attributes, state: state, petName: activePet.name,
                                    settings: settings)
        } else {
            // The routine's scheduled activities carry the pet too.
            await scheduleDay()
        }
        refresh()
    }

    /// UI tests (CI memory budget, `uiTestScenario` = "style/clip"): the active
    /// pet takes that style, and the clip to start with is returned.
    static func uiTestScenario() -> PetAnimationKind? {
        guard let text = UserDefaults.standard.string(forKey: AppSettings.Key.uiTestScenario) else { return nil }
        let parts = text.split(separator: "/").map(String.init)
        guard parts.count == 2, let style = PetRenderStyle(rawValue: parts[0]),
              let kind = PetAnimationKind(rawValue: parts[1]) else { return nil }
        let id = AppSettings.current.petID
        // A pet from a photo (the synthetic cat), saved in the library the first time.
        if id == photoSampleID, !PetLibraryStore.shared.library.custom.contains(where: { $0.id == id }),
           let pixel = PhotoPixelizer.pixelate(sampleCat(), species: .cat), let look = PhotoLook.analyze(sampleCat()) {
            let recipe = PhotoLook.recipe(species: .cat, analysis: look, name: "Micio")
            PetLibraryStore.shared.update { $0.save(PetLibrary.CustomPet(id: id, recipe: recipe, pixel: pixel)) }
        }
        PetLibraryStore.shared.update { $0.setStyle(style, for: id) }
        return kind
    }

    /// UI tests: the library id of the pet from a photo (`uiTestScenario`).
    static let photoSampleID = "custom-micio"

    /// UI tests (`uiTestSamplePets`): a pet from a photo and one from the Pet
    /// Maker, so that every kind of pet can be chosen in the library.
    static func addSamplePets() {
        guard UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestSamplePets) else { return }
        let store = PetLibraryStore.shared
        if !store.library.custom.contains(where: { $0.id == photoSampleID }),
           let pixel = PhotoPixelizer.pixelate(sampleCat(), species: .cat), let look = PhotoLook.analyze(sampleCat()) {
            let recipe = PhotoLook.recipe(species: .cat, analysis: look, name: "Micio")
            store.update { $0.save(PetLibrary.CustomPet(id: photoSampleID, recipe: recipe, pixel: pixel)) }
        }
        // "Model + colours": the dog model in the sample's colours.
        if !store.library.custom.contains(where: { $0.id == "custom-modello" }), let look = PhotoLook.analyze(sampleCat()) {
            let recipe = PhotoLook.recipe(species: .dog, analysis: look, name: "Modellino")
            store.update {
                $0.save(PetLibrary.CustomPet(id: "custom-modello", recipe: recipe,
                                             model: PhotoModels.pet(animal: .mediumDog, analysis: look)))
            }
        }
        if !store.library.custom.contains(where: { $0.id == "custom-handmade" }) {
            var recipe = PetMakerView.starterRecipe()
            recipe.name = "Fatto a mano"
            store.update { $0.save(PetLibrary.CustomPet(id: "custom-handmade", recipe: recipe)) }
        }
    }

    /// UI tests (CI, `uiTestPerfSweep`): a rig pet in every style, in calm and
    /// lively clips, one update every 2.5 s, so the widget logs its drawing
    /// time and memory. Keeps running while the test shows the island.
    func perfSweep() async {
        guard let current, let recipe = StarterPets.recipe(id: "scintilla") else { return }
        let task = UIApplication.shared.beginBackgroundTask(withName: "perf-sweep", expirationHandler: nil)
        for style in PetRenderStyle.allCases {
            for kind in [PetAnimationKind.idle, .sleep, .run] {
                var state = makeState(animation: kind, epoch: Date())
                state.pet = PetPayload(id: "scintilla", name: "Scintilla", style: style, recipe: recipe)
                await ActivityService.update(id: current.id, state: state)
                try? await Task.sleep(for: .seconds(2.5))
            }
        }
        // A pet from a photo (a synthetic ginger tabby: no Vision here), calm and lively.
        if let pixel = PhotoPixelizer.pixelate(Self.sampleCat(), species: .cat) {
            for kind in [PetAnimationKind.idle, .run] {
                var state = makeState(animation: kind, epoch: Date())
                state.pet = PetPayload(id: "photo-sample", name: "Micio", style: .pixelKawaii, recipe: nil,
                                       pixel: pixel)
                await ActivityService.update(id: current.id, state: state)
                try? await Task.sleep(for: .seconds(2.5))
            }
        }
        UIApplication.shared.endBackgroundTask(task)
    }

    /// A cut-out "photo" of a ginger tabby with a cream belly (UI tests only).
    static func sampleCat() -> RGBAImage {
        var image = RGBAImage(width: 240, height: 240)
        for y in 0..<240 {
            for x in 0..<240 {
                let bx = Double(x - 120) / 76, by = Double(y - 160) / 68
                let hx = Double(x - 120) / 56, hy = Double(y - 80) / 48
                let ear = y >= 24 && y <= 56 && (abs(Double(x - 80)) <= Double(y - 24) * 0.6
                                                 || abs(Double(x - 160)) <= Double(y - 24) * 0.6)
                let body = bx * bx + by * by <= 1
                guard body || hx * hx + hy * hy <= 1 || ear else { continue }
                if body && abs(x - 120) < 32 && y > 152 {
                    image[x, y] = RGBA(r: 245, g: 235, b: 220)
                } else {
                    image[x, y] = (y / 11) % 2 == 0 ? RGBA(r: 170, g: 80, b: 30) : RGBA(r: 236, g: 140, b: 60)
                }
            }
        }
        return image
    }

    /// Settings live in the activity attributes: restart to apply them.
    func applySettings() async {
        refresh()
        guard let current else { return }
        await start(animation: current.animation)
    }

    /// Called whenever the app comes to the foreground.
    func appBecameActive() async {
        refresh()
        recordOpening()
        // Ended activities linger on the Lock Screen, never two pets in the
        // island, scheduled routine changes planned again.
        await tidy()
        guard wantsIsland, activitiesEnabled else { return }
        let lastStart = defaults.object(forKey: Key.lastStart) as? Date ?? .distantPast
        if current == nil || Date().timeIntervalSince(lastStart) > LiveActivityPolicy.refreshAge {
            // Wake the pet, or give it a fresh 8 hours.
            await start(animation: current?.animation ?? .idle)
        }
    }

    // MARK: - Private

    /// Before tidying up: was the pet's Live Activity still there?
    private func recordOpening() {
        let id = defaults.string(forKey: Key.currentID)
        let pet = activities.first { $0.id == id }
            ?? activities.first { $0.state == .active || $0.state == .stale }
            ?? activities.first { $0.state != .pending }
        let found: OpeningCheck.Found
        if !wantsIsland {
            found = .atHome
        } else if let pet {
            found = pet.state == .active || pet.state == .stale ? .active : .closed
        } else {
            found = .missing
        }
        let check = OpeningCheck(at: Date(), found: found, state: pet.map { "\($0.state)" })
        openings = Array(([check] + openings).prefix(6))
        OpeningCheck.save(openings)
    }

    /// The pet chosen in the library (Nuvola if it was deleted).
    private var activePet: PetLibrary.Entry {
        PetLibraryStore.shared.entryOrDefault(id: AppSettings.current.petID)
    }

    private func makeState(animation: PetAnimationKind, epoch: Date,
                           day: DayDecision? = nil) -> PetActivityAttributes.ContentState {
        let pet = activePet
        var state = PetActivityAttributes.ContentState(
            animation: animation, mode: AppSettings.current.mode, epoch: epoch.flooredToSecond,
            pet: PetPayload(id: pet.id, name: pet.name, style: pet.style,
                            // The name already travels once: not again inside the recipe.
                            recipe: pet.recipe.map { var recipe = $0; recipe.name = ""; return recipe },
                            // Pets from a photo: their drawing (a few hundred bytes), or their model.
                            pixel: pet.model == nil ? pet.pixel : nil, model: pet.model))
        // "The pet's day": the activity (its pose, object and text) and what it wears.
        if DayController.isActive {
            let d = day ?? DayController.shared.decision
            if d.reason != .idle {
                state.animation = d.animation
                // A mood chosen by hand: its own pose and caption, no object.
                state.activity = d.mood == nil ? d.activity : nil
            }
            state.wear = d.wear.isEmpty ? nil : d.wear
            let day = DayController.shared
            state.routine = WidgetRoutine.pack(day.routine, on: day.options.routine)
        }
        // The extra poses ("Improve the poses") only while the state stays
        // well under the 4 KB of a Live Activity: else the island makes them.
        if state.pet?.pixel?.poses != nil, ((try? JSONEncoder().encode(state))?.count ?? 0) > 3_800 {
            state.pet?.pixel?.poses = nil
        }
        return state
    }

    private func makeAttributes(pet: PetLibrary.Entry, settings: AppSettings, startedAt: Date) -> PetActivityAttributes {
        var pack: EncodedSpritePack?
        // Rig pets travel as their recipe in the state; sheet pets (Nuvola) as before.
        if pet.recipe == nil {
            // Sprite packs have no frame rate: the 1 fps clips.
            let builtIn = BuiltInPets.artwork(id: pet.id, fast: false)
            let art = builtIn ?? PetArtResolver.placeholder
            // Channel a: keep the App Group copy fresh (built-in pets too, so the
            // channel can be tested from the diagnostics).
            if settings.artChannel != .embedded, let store = SharedPetStore(writable: true),
               let full = try? SpriteCodec.encode(art) {
                try? store.save(full, petID: pet.id)
            }
            // Channel b: when asked, or when nothing else could draw the pet.
            let needsEmbedded = settings.artChannel == .embedded || (settings.artChannel == .auto && builtIn == nil)
            if needsEmbedded { pack = try? SpriteCodec.encodeFitting(art) }
        }
        let probe = defaults.bool(forKey: AppSettings.Key.uiTestGeometryProbe)
        let fpsProbe = defaults.bool(forKey: AppSettings.Key.fpsProbe)
        let version = BuiltInPets.definition(id: pet.id)?.version ?? 1
        return PetActivityAttributes(petID: pet.id, petName: pet.name, petVersion: version, startedAt: startedAt,
                                     channel: settings.artChannel, art: pack, showsDiagnostics: settings.diagnostics,
                                     geometryProbe: probe ? true : nil, fpsProbe: fpsProbe ? true : nil)
    }

    private func scheduleFollowUps(after start: Date, attributes: PetActivityAttributes,
                                   state: PetActivityAttributes.ContentState, petName: String,
                                   settings: AppSettings) async {
        var chainEnd = LiveActivityPolicy.expiry(of: start)
        defaults.removeObject(forKey: Key.successorAt)
        if settings.autoRestart {
            let at = LiveActivityPolicy.successorStart(after: start, quiet: settings.quietHours ? .night : nil,
                                                       calendar: .current)
            var next = state
            next.animation = .idle
            next.epoch = at.flooredToSecond
            let alert = AlertConfiguration(title: LocalizedStringResource("\(petName) is back!"),
                                           body: LocalizedStringResource("Fresh from a nap, back in the island."),
                                           sound: .named("isolina-plin.wav"))
            do {
                _ = try ActivityService.schedule(attributes: attributes, state: next, at: at, alert: alert)
                defaults.set(at, forKey: Key.successorAt)
                chainEnd = LiveActivityPolicy.expiry(of: at)
            } catch {
                // No technical error: the return is planned again at the next opening.
                if ActivityService.isTooMany(error) { noteLimit() }
            }
        }
        if settings.wakeNotification {
            await WakeNotification.schedule(at: chainEnd, petName: petName)
        } else {
            WakeNotification.cancel()
        }
        await scheduleDay()
    }

    // MARK: - The pet's day with the app closed

    /// Most Live Activities scheduled ahead for the routine (within the budget).
    static let dayScheduleLimit = LiveActivityBudget.dayChangesMax

    /// The routine's next changes (main ones, the next 8 hours) as Live
    /// Activities that start by themselves at their time: the pet changes
    /// activity even with the app closed. The previous ones are replaced.
    private func scheduleDay() async {
        let old = defaults.dictionary(forKey: Key.dayScheduled) as? [String: Date] ?? [:]
        let pendingOld = Set(activities.filter { $0.state == .pending && old[$0.id] != nil }.map(\.id))
        if !pendingOld.isEmpty { await ActivityService.end(ids: pendingOld) }
        var kept = old.filter { !pendingOld.contains($0.key) && $0.value <= Date() }
        refresh()
        let room = LiveActivityBudget.dayChanges(items.filter { !pendingOld.contains($0.id) }, limit: activityLimit)
        let day = DayController.shared
        guard DayController.isActive, wantsIsland, current != nil, day.options.routine else {
            defaults.set(kept, forKey: Key.dayScheduled)
            return
        }
        let now = Date()
        let changes = PetDayEngine.routineChanges(day.input(at: now), until: now.addingTimeInterval(8 * 3600))
            .filter { $0.activity != .idle }
            .prefix(min(Self.dayScheduleLimit, room))
        let settings = AppSettings.current
        let pet = activePet
        let chainStart = defaults.object(forKey: Key.chainStart) as? Date ?? now
        let attributes = makeAttributes(pet: pet, settings: settings, startedAt: chainStart)
        for change in changes {
            let planned = day.planned(at: change.start)
            let state = makeState(animation: planned.activity.animation, epoch: change.start.flooredToSecond,
                                  day: planned)
            let alert = AlertConfiguration(title: LocalizedStringResource(stringLiteral: pet.name),
                                           body: LocalizedStringResource(stringLiteral: PetText.caption(planned.activity)),
                                           sound: .named("isolina-quiet.wav"))
            do {
                kept[try ActivityService.schedule(attributes: attributes, state: state, at: change.start,
                                                  alert: alert)] = change.start
            } catch {
                if ActivityService.isTooMany(error) { noteLimit() }
                break
            }
        }
        defaults.set(kept, forKey: Key.dayScheduled)
    }

    /// Of several live activities, the one that started last (scheduled ones by their start).
    private func newestLive(_ live: [PetActivitySnapshot]) -> PetActivitySnapshot? {
        let starts = defaults.dictionary(forKey: Key.dayScheduled) as? [String: Date] ?? [:]
        let currentID = defaults.string(forKey: Key.currentID)
        let lastStart = defaults.object(forKey: Key.lastStart) as? Date ?? .distantPast
        func start(_ a: PetActivitySnapshot) -> Date { starts[a.id] ?? (a.id == currentID ? lastStart : .distantPast) }
        return live.max { start($0) < start($1) }
    }
}
