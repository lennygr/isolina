import Foundation

/// "Look-alike", closer to the real pet: the breed Vision recognises
/// (`VNClassifyImageRequest`; labels checked in the SDK probe,
/// `ci-probe-xcode-27/probe/xcode-27/vision-labels.txt`) picks the Pet Maker
/// parts that make it recognisable. Unknown labels change nothing.
public enum BreedLook {
    public struct Parts: Hashable, Sendable {
        public var species: PetSpecies
        public var body: PetBody?
        public var ears: PetEars?
        public var tail: PetTail?
        public var cheeks: PetCheeks?
        public var mouth: PetMouth?
        public var eyes: PetEyes?
    }

    /// Vision's labels that name a breed (or species), with their parts.
    public static let table: [String: Parts] = [
        "dachshund": Parts(species: .dog, body: .long, ears: .lop, tail: .cat, mouth: .smile),
        "basset": Parts(species: .dog, body: .long, ears: .lop, cheeks: .jowls, mouth: .wide, eyes: .dot),
        "corgi": Parts(species: .dog, body: .long, ears: .fox, tail: .puff, mouth: .smile),
        "beagle": Parts(species: .dog, body: .round, ears: .lop, tail: .cat, mouth: .smile),
        "spaniel": Parts(species: .dog, body: .round, ears: .lop, tail: .fluffy, mouth: .smile, eyes: .big),
        "bulldog": Parts(species: .dog, body: .chubby, ears: .bear, tail: .none, cheeks: .jowls, mouth: .wide, eyes: .dot),
        "pug": Parts(species: .dog, body: .chubby, ears: .puppy, tail: .curl, cheeks: .jowls, mouth: .wide, eyes: .big),
        "saint_bernard": Parts(species: .dog, body: .chubby, ears: .puppy, tail: .fluffy, cheeks: .jowls, mouth: .wide),
        "newfoundland": Parts(species: .dog, body: .chubby, ears: .puppy, tail: .fluffy, cheeks: .jowls),
        "bernese_mountain": Parts(species: .dog, body: .chubby, ears: .puppy, tail: .fluffy, mouth: .smile),
        "rottweiler": Parts(species: .dog, body: .chubby, ears: .puppy, tail: .none, mouth: .wide),
        "pitbull": Parts(species: .dog, body: .chubby, ears: .bear, tail: .cat, mouth: .wide),
        "chihuahua": Parts(species: .dog, body: .slim, ears: .fox, tail: .cat, mouth: .tiny, eyes: .big),
        "pomeranian": Parts(species: .dog, body: .round, ears: .fox, tail: .fluffy, mouth: .tiny),
        "husky": Parts(species: .dog, body: .round, ears: .fox, tail: .fluffy, mouth: .smile),
        "german_shepherd": Parts(species: .dog, body: .slim, ears: .fox, tail: .fluffy, mouth: .smile),
        "australian_shepherd": Parts(species: .dog, body: .round, ears: .puppy, tail: .fluffy, mouth: .smile),
        "collie": Parts(species: .dog, body: .slim, ears: .fox, tail: .fluffy, mouth: .smile),
        "sheepdog": Parts(species: .dog, body: .chubby, ears: .puppy, tail: .puff, mouth: .smile),
        "poodle": Parts(species: .dog, body: .round, ears: .puppy, tail: .puff, mouth: .tiny),
        "bichon": Parts(species: .dog, body: .round, ears: .puppy, tail: .puff, mouth: .tiny, eyes: .dot),
        "schnauzer": Parts(species: .dog, body: .round, ears: .puppy, tail: .cat, mouth: .wide),
        "terrier": Parts(species: .dog, body: .round, ears: .puppy, tail: .cat, mouth: .smile),
        "jack_russell_terrier": Parts(species: .dog, body: .slim, ears: .puppy, tail: .cat, mouth: .smile),
        "retriever": Parts(species: .dog, body: .round, ears: .puppy, tail: .fluffy, mouth: .smile),
        "setter": Parts(species: .dog, body: .slim, ears: .lop, tail: .fluffy, mouth: .smile),
        "weimaraner": Parts(species: .dog, body: .slim, ears: .lop, tail: .cat, mouth: .smile),
        "dalmatian": Parts(species: .dog, body: .slim, ears: .puppy, tail: .cat, mouth: .smile),
        "doberman": Parts(species: .dog, body: .slim, ears: .fox, tail: .none, mouth: .smile),
        "greyhound": Parts(species: .dog, body: .slim, ears: .puppy, tail: .cat, mouth: .tiny),
        "kitten": Parts(species: .cat, eyes: .big),
        "rabbit": Parts(species: .bunny),
        "hamster": Parts(species: .hamster),
    ]

    /// The best label found in the photo (highest confidence among the known ones).
    public static func best(_ labels: [(identifier: String, confidence: Double)], minimum: Double = 0.2)
        -> (label: String, parts: Parts)? {
        labels.filter { $0.confidence >= minimum && table[$0.identifier] != nil }
            .max { $0.confidence < $1.confidence }
            .map { (label: $0.identifier, parts: table[$0.identifier]!) }
    }

    /// The recipe with the breed's parts (only where they fit its species).
    public static func apply(_ parts: Parts, to recipe: PetRecipe) -> PetRecipe {
        guard parts.species == recipe.species else { return recipe }
        var r = recipe
        if let v = parts.body { r.body = v }
        if let v = parts.ears { r.ears = v }
        if let v = parts.tail { r.tail = v }
        if let v = parts.cheeks { r.cheeks = v }
        if let v = parts.mouth { r.mouth = v }
        if let v = parts.eyes { r.eyes = v }
        return r
    }
}
