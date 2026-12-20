import Foundation
import PetCore
import PetCoreUI

/// Localised texts shown with the pet (app and widget).
enum PetText {
    static func caption(_ kind: PetAnimationKind) -> String {
        switch kind {
        case .idle: String(localized: "Purring softly")
        case .blink: String(localized: "Looking at you")
        case .sleep: String(localized: "Sweet dreams")
        case .happy: String(localized: "So happy!")
        case .love: String(localized: "Loves you")
        case .eat: String(localized: "Snack time")
        case .run: String(localized: "Zoomies!")
        case .tired: String(localized: "A bit sleepy")
        case .dance: String(localized: "Dancing")
        case .wave: String(localized: "Says hi")
        case .stretch: String(localized: "Big stretch")
        }
    }

    static func animationName(_ kind: PetAnimationKind) -> String {
        switch kind {
        case .idle: String(localized: "Purr")
        case .blink: String(localized: "Wink")
        case .sleep: String(localized: "Nap")
        case .happy: String(localized: "Joy")
        case .love: String(localized: "Cuddles")
        case .eat: String(localized: "Snack")
        case .run: String(localized: "Run")
        case .tired: String(localized: "Sleepy")
        case .dance: String(localized: "Dance")
        case .wave: String(localized: "Hello")
        case .stretch: String(localized: "Stretch")
        }
    }

    /// The island's text for an activity of "the pet's day".
    static func caption(_ activity: DayActivity) -> String {
        switch activity {
        case .idle: String(localized: "Purring softly")
        case .sleeping: String(localized: "Sweet dreams")
        case .wakingUp: String(localized: "Waking up")
        case .breakfast: String(localized: "Having breakfast")
        case .working: String(localized: "Working")
        case .studying: String(localized: "Studying")
        case .reading: String(localized: "Reading")
        case .walking: String(localized: "Out for a walk")
        case .running: String(localized: "Running")
        case .workout: String(localized: "Working out")
        case .cycling: String(localized: "Cycling")
        case .swimming: String(localized: "Swimming in the sea")
        case .sunbathing: String(localized: "Sunbathing")
        case .shopping: String(localized: "Shopping")
        case .lunch: String(localized: "Having lunch")
        case .snack: String(localized: "Snack time")
        case .nap: String(localized: "Napping")
        case .cooking: String(localized: "Cooking")
        case .dinner: String(localized: "Having dinner")
        case .aperitif: String(localized: "Aperitivo time")
        case .relaxing: String(localized: "Relaxing with TV")
        case .driving: String(localized: "In the car")
        case .train: String(localized: "On the train")
        case .plane: String(localized: "Flying")
        case .party: String(localized: "Partying")
        case .yoga: String(localized: "Doing yoga")
        case .gaming: String(localized: "Playing video games")
        case .charging: String(localized: "Eating with the phone")
        case .lowBattery: String(localized: "Low on energy")
        case .powerSaving: String(localized: "Sleeping to save energy")
        case .dancing: String(localized: "Dancing to your music")
        case .gardening: String(localized: "Gardening")
        case .picnic: String(localized: "Having a picnic")
        }
    }

    static var together: String { String(localized: "Together") }

    static func source(_ source: ArtSource) -> String {
        switch source {
        case .builtIn: String(localized: "art: built-in")
        case .appGroup: String(localized: "art: App Group")
        case .embedded: String(localized: "art: activity data")
        case .placeholder: String(localized: "art: placeholder")
        case .recipe: String(localized: "art: recipe")
        }
    }
}

extension PetIslandModel {
    /// The model drawn by the Live Activity for `attributes` + `state`.
    init(attributes: PetActivityAttributes, state: PetActivityAttributes.ContentState, isStale: Bool) {
        let resolved = PetArtResolver.resolve(attributes, state: state)
        self.init(artwork: resolved.artwork, animation: state.animation, name: state.pet?.name ?? attributes.petName,
                  caption: state.activity.map { PetText.caption($0) } ?? PetText.caption(state.animation), togetherLabel: PetText.together,
                  footnote: attributes.showsDiagnostics ? PetText.source(resolved.source) : nil,
                  mode: state.mode, epoch: state.epoch, startedAt: attributes.startedAt, isStale: isStale,
                  showsDebug: attributes.showsDiagnostics, style: state.pet?.style ?? .pixelKawaii)
    }
}
