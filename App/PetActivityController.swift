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

    private enum Key {
        static let wantsIsland = "state.wantsIsland"
        static let lastStart = "state.lastStart"
        static let chainStart = "state.chainStart"
        static let successorAt = "state.successorAt"
        static let currentID = "state.currentID"
    }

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
        let previous = Set(activities.map(\.id))
        do {
            let id = try ActivityService.request(attributes: attributes, state: state)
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
            lastError = String(localized: "Could not start the Live Activity: \(error.localizedDescription)")
        }
        refresh()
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

    /// The active pet changed (or its style): the island switches at once,
    /// with an update instead of a new activity.
    func petChanged() async {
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
        }
        refresh()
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
        UIApplication.shared.endBackgroundTask(task)
    }

    /// CI memory lab (branch memlab): one activity per variant, each drawn by a
    /// fresh widget process (the widget exits once it has measured).
    func memLab() async {
        struct Variant { var id: String; var pet: String; var style: PetRenderStyle; var kind: PetAnimationKind
                         var mode: PetAnimationMode = .timer; var diag = false }
        struct Step { var pet: String; var style: PetRenderStyle; var kind: PetAnimationKind }
        let variants = [
            Variant(id: "n1-diag", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "n1-diag-trim", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "n1-diag-trim-smin", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "n1-diag-trim-smin-plain", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "n1-diag-trim-smin-nosym", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "n1-bare", pet: "nuvola", style: .pixelKawaii, kind: .idle),
            Variant(id: "n1-bare-text", pet: "nuvola", style: .pixelKawaii, kind: .idle),
            Variant(id: "n1", pet: "nuvola", style: .pixelKawaii, kind: .idle),
            Variant(id: "r4-run-diag", pet: "scintilla", style: .pixelKawaii, kind: .run, diag: true),
            Variant(id: "r4-run-diag-trim-smin", pet: "scintilla", style: .pixelKawaii, kind: .run, diag: true),
            Variant(id: "r1-clay-diag", pet: "scintilla", style: .claySticker, kind: .idle, diag: true),
            Variant(id: "r1-clay-diag-trim-smin", pet: "scintilla", style: .claySticker, kind: .idle, diag: true),
            Variant(id: "n1-diag-trim-smin-nogeo", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "r4c-diag-trim-smin", pet: "scintilla", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "seq-diag", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
            Variant(id: "seq-diag-trim-smin", pet: "nuvola", style: .pixelKawaii, kind: .idle, diag: true),
        ]
        // Sequences: the same activity updated in one widget process.
        let steps = [Step(pet: "scintilla", style: .pixelKawaii, kind: .run),
                     Step(pet: "scintilla", style: .claySticker, kind: .idle),
                     Step(pet: "scintilla", style: .softPastel, kind: .dance),
                     Step(pet: "nuvola", style: .pixelKawaii, kind: .idle)]
        for v in variants {
            await ActivityService.end(ids: nil)
            // The widget that drew the ended activity exits 3 s after drawing.
            try? await Task.sleep(for: .seconds(4.5))
            let entry = PetLibraryStore.shared.entryOrDefault(id: v.pet)
            var settings = AppSettings.current
            settings.diagnostics = v.diag
            var attributes = makeAttributes(pet: entry, settings: settings, startedAt: Date())
            attributes.lab = v.id
            let recipe = entry.recipe.map { var r = $0; r.name = ""; return r }
            let state = PetActivityAttributes.ContentState(
                animation: v.kind, mode: v.mode, epoch: Date().flooredToSecond,
                pet: PetPayload(id: entry.id, name: entry.name, style: v.style, recipe: recipe))
            let id = try? ActivityService.request(attributes: attributes, state: state)
            try? await Task.sleep(for: .seconds(7))
            guard v.id.hasPrefix("seq"), let id else { continue }
            for step in steps {
                let e = PetLibraryStore.shared.entryOrDefault(id: step.pet)
                let r = e.recipe.map { var r = $0; r.name = ""; return r }
                let next = PetActivityAttributes.ContentState(
                    animation: step.kind, mode: .timer, epoch: Date().flooredToSecond,
                    pet: PetPayload(id: e.id, name: e.name, style: step.style, recipe: r))
                await ActivityService.update(id: id, state: next)
                try? await Task.sleep(for: .seconds(5))
            }
        }
        await ActivityService.end(ids: nil)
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
        // Ended activities linger on the Lock Screen for hours: clear them.
        let ended = Set(activities.filter { $0.state == .ended }.map(\.id))
        if !ended.isEmpty { await ActivityService.end(ids: ended) }
        // Never two pets in the island.
        let live = activities.filter { $0.state == .active || $0.state == .stale }
        if live.count > 1, let keep = current {
            await ActivityService.end(ids: Set(live.map(\.id)).subtracting([keep.id]))
        }
        refresh()
        guard wantsIsland, activitiesEnabled else { return }
        let lastStart = defaults.object(forKey: Key.lastStart) as? Date ?? .distantPast
        if current == nil || Date().timeIntervalSince(lastStart) > LiveActivityPolicy.refreshAge {
            // Wake the pet, or give it a fresh 8 hours.
            await start(animation: current?.animation ?? .idle)
        }
    }

    // MARK: - Private

    /// The pet chosen in the library (Nuvola if it was deleted).
    private var activePet: PetLibrary.Entry {
        PetLibraryStore.shared.entryOrDefault(id: AppSettings.current.petID)
    }

    private func makeState(animation: PetAnimationKind, epoch: Date) -> PetActivityAttributes.ContentState {
        let pet = activePet
        return PetActivityAttributes.ContentState(
            animation: animation, mode: AppSettings.current.mode, epoch: epoch.flooredToSecond,
            pet: PetPayload(id: pet.id, name: pet.name, style: pet.style,
                            // The name already travels once: not again inside the recipe.
                            recipe: pet.recipe.map { var recipe = $0; recipe.name = ""; return recipe }))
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
                lastError = String(localized: "Could not schedule the return: \(error.localizedDescription)")
            }
        }
        if settings.wakeNotification {
            await WakeNotification.schedule(at: chainEnd, petName: petName)
        } else {
            WakeNotification.cancel()
        }
    }
}
