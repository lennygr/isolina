import ActivityKit
import Foundation
import Observation
import PetCore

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
        let pet = BuiltInPets.definition(id: settings.petID) ?? BuiltInPets.nuvola
        let now = Date()
        let chainStart = current != nil ? (defaults.object(forKey: Key.chainStart) as? Date ?? now) : now
        let attributes = makeAttributes(pet: pet, settings: settings, startedAt: chainStart)
        let state = PetActivityAttributes.ContentState(animation: animation, mode: settings.mode,
                                                       epoch: now.flooredToSecond)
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
        let state = PetActivityAttributes.ContentState(animation: kind, mode: AppSettings.current.mode,
                                                       epoch: Date().flooredToSecond)
        await ActivityService.update(id: current.id, state: state)
        refresh()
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

    private func makeAttributes(pet: PetDefinition, settings: AppSettings, startedAt: Date) -> PetActivityAttributes {
        let builtIn = BuiltInPets.artwork(id: pet.id)
        let art = builtIn ?? PetArtResolver.placeholder
        // Channel a: keep the App Group copy fresh (built-in pets too, so the
        // channel can be tested from the diagnostics).
        if settings.artChannel != .embedded, let store = SharedPetStore(writable: true),
           let full = try? SpriteCodec.encode(art) {
            try? store.save(full, petID: pet.id)
        }
        // Channel b: when asked, or when nothing else could draw the pet.
        let needsEmbedded = settings.artChannel == .embedded || (settings.artChannel == .auto && builtIn == nil)
        var pack: EncodedSpritePack?
        if needsEmbedded { pack = try? SpriteCodec.encodeFitting(art) }
        let probe = defaults.bool(forKey: AppSettings.Key.uiTestGeometryProbe)
        let fpsProbe = defaults.bool(forKey: AppSettings.Key.fpsProbe)
        return PetActivityAttributes(petID: pet.id, petName: pet.name, petVersion: pet.version, startedAt: startedAt,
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
