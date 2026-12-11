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
                  caption: PetText.caption(state.animation), togetherLabel: PetText.together,
                  footnote: attributes.showsDiagnostics ? PetText.source(resolved.source) : nil,
                  mode: state.mode, epoch: state.epoch, startedAt: attributes.startedAt, isStale: isStale,
                  showsDebug: attributes.showsDiagnostics, style: state.pet?.style ?? .pixelKawaii)
    }
}
