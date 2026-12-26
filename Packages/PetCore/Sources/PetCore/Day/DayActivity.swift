import Foundation

/// What the pet is doing in "the pet's day" (Phase 5): a pose of its own
/// animations plus a small shared object (`DayProp`). Only the id travels to
/// the Live Activity.
public enum DayActivity: String, Codable, CaseIterable, Hashable, Sendable {
    case idle
    case sleeping, wakingUp, breakfast, working, studying, reading
    case walking, running, workout, cycling, swimming, sunbathing, shopping
    case lunch, snack, nap, cooking, dinner, aperitif, relaxing
    case driving, train, plane, party, yoga, gaming
    // Phone reactions.
    case charging, lowBattery, powerSaving, dancing
    // More ideas: gardening on the balcony, a picnic, and a cuddle in the rain.
    case gardening, picnic

    /// The pet's own animation for the activity.
    public var animation: PetAnimationKind {
        switch self {
        case .idle: .idle
        case .sleeping, .nap, .powerSaving, .sunbathing: .sleep
        case .wakingUp, .yoga, .workout: .stretch
        case .breakfast, .lunch, .snack, .dinner, .charging, .picnic: .eat
        case .working, .cooking, .relaxing, .gaming, .driving, .gardening: .idle
        case .studying, .reading, .train, .plane: .blink
        case .walking, .shopping, .swimming: .happy
        case .running, .cycling: .run
        case .aperitif: .love
        case .party, .dancing: .dance
        case .lowBattery: .tired
        }
    }

    /// The object drawn next to (or on) the pet.
    public var prop: DayProp? {
        switch self {
        case .idle, .walking, .running, .lowBattery: nil
        case .sleeping, .nap: .pillow
        case .wakingUp: .sun
        case .breakfast: .mug
        case .working: .laptop
        case .studying, .reading: .book
        case .workout: .dumbbell
        case .cycling: .bike
        case .swimming: .ring
        case .sunbathing: .parasol
        case .shopping: .bags
        case .lunch, .dinner: .plate
        case .snack, .charging: .cookie
        case .cooking: .pan
        case .aperitif: .glass
        case .relaxing: .tv
        case .driving: .car
        case .train: .train
        case .plane: .plane
        case .party: .discoBall
        case .yoga: .mat
        case .gaming: .gamepad
        case .powerSaving: .sleepMask
        case .dancing: .headphones
        case .gardening: .flower
        case .picnic: .basket
        }
    }

    /// The activities "What is Nuvola doing?" offers by hand: all but the
    /// automatic phone reactions (charging, low battery, Low Power Mode).
    public static let pickable: [DayActivity] = allCases.filter {
        ![.charging, .lowBattery, .powerSaving].contains($0)
    }
}
