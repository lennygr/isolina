import Foundation
import PetCore
import WidgetKit

/// Writes what the Home and Lock Screen widgets show (`WidgetSnapshot`, App
/// Group) and reloads them only when it changed.
@MainActor
enum WidgetFeed {
    static func payload(_ e: PetLibrary.Entry) -> PetPayload {
        PetPayload(id: e.id, name: e.name, style: e.style, recipe: e.recipe,
                   pixel: e.model == nil ? e.pixel : nil, model: e.model)
    }

    static func publish() {
        if snapshot().save() { WidgetCenter.shared.reloadAllTimelines() }
    }

    static func snapshot() -> WidgetSnapshot {
        let store = PetLibraryStore.shared
        let settings = AppSettings.current
        var s = WidgetSnapshot(active: payload(store.entryOrDefault(id: settings.petID)))
        s.pets = store.entries.filter(\.isCustom).map(payload)
        s.mode = settings.mode
        if DayController.isActive {
            let day = DayController.shared
            let now = Date()
            s.now = WidgetStep(at: now, day.decision)
            s.nowUntil = day.decision.until
            s.options = day.options
            s.routine = day.routine
            s.weather = day.weather
            s.birthdays = day.input(at: now).birthdays
            s.diary = day.diary.day(now)
        }
        return s
    }
}
