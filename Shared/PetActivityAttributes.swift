import ActivityKit
import Foundation
import PetCore

/// Where the widget takes the pet's pixels from.
enum ArtChannel: String, Codable, CaseIterable, Hashable, Sendable {
    /// Built-in art, then the App Group, then the data inside the activity.
    case auto
    /// Only the shared App Group container (channel a).
    case appGroup
    /// Only the sprite pack travelling inside the activity (channel b).
    case embedded
}

/// The pet drawn by the Live Activity. Rig pets travel as their recipe (a few
/// hundred bytes): they need neither the App Group nor a sprite pack.
struct PetPayload: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var style: PetRenderStyle
    /// Nil for sheet pets (Nuvola), drawn from the built-in art.
    var recipe: PetRecipe?
    /// Pets from a photo: the drawing at rest (a few hundred bytes), drawn
    /// instead of the recipe.
    var pixel: PixelPet? = nil
    /// Pets from a species model: the model and its colours (under 200 bytes).
    var model: PhotoModelPet? = nil

    enum CodingKeys: String, CodingKey {
        case id = "i", name = "n", style = "s", recipe = "r", pixel = "x", model = "m"
    }
}

/// Static data of the pet's Live Activity. Static + dynamic data must stay
/// under 4 KB (see `IsolinaTests`).
struct PetActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var animation: PetAnimationKind
        var mode: PetAnimationMode
        /// Whole-second phase shared by every timer mask.
        var epoch: Date
        /// The pet in the island: switching pet is an update, not a new
        /// activity. Nil: the pet of the attributes (older activities).
        var pet: PetPayload? = nil
        /// "The pet's day": what it is doing (only the id travels) and what
        /// it wears for the weather and the festivities.
        var activity: DayActivity? = nil
        var wear: [DayWear]? = nil
        /// The routine's times (`WidgetRoutine`, about 40 bytes): the Home and
        /// Lock Screen widgets work out the next changes from them without
        /// the App Group. Nil: "The pet's day" is off.
        var routine: [Int]? = nil
    }

    var petID: String
    var petName: String
    var petVersion: Int
    /// When the pet first entered the island ("together for...").
    var startedAt: Date
    var channel: ArtChannel
    /// Sprite pack (channel b). Nil when the widget can find the art elsewhere.
    var art: EncodedSpritePack?
    /// Shows which channel drew the pet (diagnostics).
    var showsDiagnostics: Bool
    /// UI tests only: empty compact views, so the simulator draws the island
    /// at its resting size and CI can measure it.
    var geometryProbe: Bool? = nil
    /// Diagnostics and CI: the compact island shows the frame-rate probe
    /// (`FpsProbeViews`) instead of the pet.
    var fpsProbe: Bool? = nil
}
