import Foundation
import PetCore

/// Names, icons and reasons of "the pet's day" (app only).
enum DayTexts {
    static func icon(_ a: DayActivity) -> String {
        switch a {
        case .idle: "pawprint.fill"
        case .sleeping, .nap: "moon.zzz.fill"
        case .wakingUp: "sunrise.fill"
        case .breakfast: "cup.and.saucer.fill"
        case .working: "laptopcomputer"
        case .studying, .reading: "book.fill"
        case .walking: "figure.walk"
        case .running: "figure.run"
        case .workout: "dumbbell.fill"
        case .cycling: "bicycle"
        case .swimming: "figure.pool.swim"
        case .sunbathing: "sun.max.fill"
        case .shopping: "bag.fill"
        case .lunch, .dinner: "fork.knife"
        case .snack, .charging: "birthday.cake.fill"
        case .cooking: "frying.pan.fill"
        case .aperitif: "wineglass.fill"
        case .relaxing: "tv.fill"
        case .driving: "car.fill"
        case .train: "tram.fill"
        case .plane: "airplane"
        case .party: "party.popper.fill"
        case .yoga: "figure.yoga"
        case .gaming: "gamecontroller.fill"
        case .lowBattery: "battery.25percent"
        case .powerSaving: "battery.100percent.bolt"
        case .dancing: "headphones"
        case .gardening: "leaf.fill"
        case .picnic: "basket.fill"
        }
    }

    /// "Has lunch: it's lunchtime".
    static func reason(_ r: DayReason) -> String {
        switch r {
        case .manual: String(localized: "you chose it")
        case .charging: String(localized: "the phone is charging")
        case .lowBattery: String(localized: "the battery is low")
        case .powerSaving: String(localized: "Low Power Mode is on")
        case .headphones: String(localized: "headphones are connected")
        case .carPlay: String(localized: "CarPlay is connected")
        case .music: String(localized: "music is playing")
        case .workout: String(localized: "you are working out")
        case .focus: String(localized: "because of your Focus")
        case .motion(let m):
            switch m {
            case .walking: String(localized: "you are walking")
            case .running: String(localized: "you are running")
            case .cycling: String(localized: "you are cycling")
            case .automotive: String(localized: "you are travelling")
            }
        case .place(let p):
            switch p {
            case .beach: String(localized: "you are at the seaside")
            case .work: String(localized: "you are at work")
            case .gym: String(localized: "you are at the gym")
            case .school: String(localized: "you are at school")
            case .shop: String(localized: "you are in a shop")
            case .nightlife: String(localized: "you are out at night")
            case .restaurant, .cafe: String(localized: "you are at a restaurant or café")
            case .station: String(localized: "you are at the station")
            case .airport: String(localized: "you are at the airport")
            case .park: String(localized: "you are in a park")
            case .home, .custom: String(localized: "you are in one of your places")
            }
        case .routine: String(localized: "it's that time of day")
        case .idle: String(localized: "nothing special")
        }
    }
}
