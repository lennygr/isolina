import Foundation

/// The sounds a pet makes, each in its own voice (`PetSoundDesigner`).
///
/// A new sound is a case here and its score in `PetSoundDesigner`; a new
/// activity (breakfast, gym, a party...) picks its sound in one line, like the
/// animations in `cue(for:)`.
public enum PetSoundCue: String, CaseIterable, Codable, Hashable, Sendable {
    /// Its typical call: miao, bau, squit...
    case call
    /// Purrs (cats), snores (the others).
    case purr
    case yawn
    case giggle
    case sneeze
    case nom
    case whistle
    case heart
    /// Snorts: snorty pets only.
    case snort
    /// The little voice that speaks in syllables.
    case babble

    /// A pet's sounds: 9, or 10 with the snorts.
    public static func cues(for voice: PetVoice) -> [PetSoundCue] {
        allCases.filter { $0 != .snort || voice.snorty }
    }

    /// The sound that goes with an animation.
    public static func cue(for kind: PetAnimationKind) -> PetSoundCue {
        switch kind {
        case .idle, .run: .call
        case .blink, .wave: .babble
        case .sleep: .purr
        case .eat: .nom
        case .happy: .giggle
        case .love: .heart
        case .tired, .stretch: .yawn
        case .dance: .whistle
        }
    }
}
