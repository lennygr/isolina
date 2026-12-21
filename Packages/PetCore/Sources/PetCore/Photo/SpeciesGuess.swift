import Foundation

/// The animal in a photo, from Vision's image labels (`ClassifyImageRequest`,
/// labels listed by the SDK probe in `vision-labels.txt`) and its cat/dog
/// recogniser: the three likeliest with a percentage, never "cat" by default.
public enum PhotoAnimal: String, Codable, CaseIterable, Hashable, Sendable {
    case smallDog, mediumDog, largeDog, cat, rabbit, hamster, guineaPig, ferret, chinchilla
    case smallBird, parrot, chicken, duck, fish, turtle, lizard, snake, frog
    case horse, donkey, cow, pig, sheep, goat, hedgehog, fox, bear, panda, penguin, monkey
    case insect

    public enum Family: String, Codable, CaseIterable, Hashable, Sendable {
        case smallQuadruped, largeQuadruped, bird, fish, reptile, amphibian, insect
    }

    public var family: Family {
        switch self {
        case .smallDog, .mediumDog, .cat, .rabbit, .hamster, .guineaPig, .ferret, .chinchilla, .hedgehog, .fox,
             .monkey: .smallQuadruped
        case .largeDog, .horse, .donkey, .cow, .pig, .sheep, .goat, .bear, .panda: .largeQuadruped
        case .smallBird, .parrot, .chicken, .duck, .penguin: .bird
        case .fish: .fish
        case .turtle, .lizard, .snake: .reptile
        case .frog: .amphibian
        case .insect: .insect
        }
    }

    /// The species the pet is drawn as (the nearest of the collection).
    public var species: PetSpecies {
        switch self {
        case .smallDog, .mediumDog, .largeDog, .fox: return .dog
        case .cat: return .cat
        case .rabbit: return .bunny
        case .hamster, .guineaPig, .chinchilla, .ferret, .hedgehog: return .hamster
        case .bear, .panda: return .bear
        case .penguin: return .penguin
        case .frog: return .frog
        default: break
        }
        switch family {
        case .smallQuadruped: return .hamster
        case .largeQuadruped: return .bear
        case .bird: return .penguin
        case .reptile, .amphibian: return .frog
        case .fish, .insect: return .mochi
        }
    }
}

public enum SpeciesGuess {
    public struct Guess: Hashable, Sendable {
        public var animal: PhotoAnimal
        /// 0–100, among the animals found.
        public var percent: Int

        public init(animal: PhotoAnimal, percent: Int) {
            self.animal = animal
            self.percent = percent
        }
    }

    /// Vision label → animals it points to, with a weight (a breed names the
    /// dog's size; "rodent" or "poultry" leave a choice).
    public static let labels: [String: [(PhotoAnimal, Double)]] = {
        var t: [String: [(PhotoAnimal, Double)]] = [
            "dog": [(.mediumDog, 0.5), (.smallDog, 0.3), (.largeDog, 0.2)],
            "canine": [(.mediumDog, 0.4), (.smallDog, 0.2), (.largeDog, 0.2), (.fox, 0.2)],
            "hound": [(.mediumDog, 0.6), (.largeDog, 0.4)],
            "cat": [(.cat, 1)], "adult_cat": [(.cat, 1)], "kitten": [(.cat, 1)], "feline": [(.cat, 1)],
            "rabbit": [(.rabbit, 1)],
            "hamster": [(.hamster, 1)], "gerbil": [(.hamster, 1)],
            "rodent": [(.hamster, 0.4), (.guineaPig, 0.35), (.chinchilla, 0.15), (.rabbit, 0.1)],
            "rat": [(.hamster, 0.6), (.ferret, 0.4)],
            "ferret": [(.ferret, 1)], "otter": [(.ferret, 1)],
            "chinchilla": [(.chinchilla, 1)],
            "squirrel": [(.chinchilla, 0.5), (.hamster, 0.5)],
            "bird": [(.smallBird, 0.6), (.parrot, 0.2), (.chicken, 0.1), (.duck, 0.1)],
            "sparrow": [(.smallBird, 1)], "pigeon": [(.smallBird, 1)], "owl": [(.smallBird, 1)],
            "eagle": [(.smallBird, 1)],
            "parrot": [(.parrot, 1)], "parakeet": [(.parrot, 0.6), (.smallBird, 0.4)], "cockatoo": [(.parrot, 1)],
            "poultry": [(.chicken, 0.6), (.duck, 0.4)],
            "swan": [(.duck, 1)],
            "penguin": [(.penguin, 1)],
            "fish": [(.fish, 1)], "goldfish": [(.fish, 1)], "koi": [(.fish, 1)], "guppy": [(.fish, 1)],
            "clownfish": [(.fish, 1)], "fishbowl": [(.fish, 0.8)], "fishtank": [(.fish, 0.8)],
            "aquarium": [(.fish, 0.8)],
            "turtle": [(.turtle, 1)], "tortoise": [(.turtle, 1)],
            "lizard": [(.lizard, 1)], "gecko": [(.lizard, 1)], "iguana": [(.lizard, 1)], "chameleon": [(.lizard, 1)],
            "reptile": [(.lizard, 0.4), (.turtle, 0.35), (.snake, 0.25)],
            "snake": [(.snake, 1)], "snake_other": [(.snake, 1)], "python": [(.snake, 1)],
            "rattlesnake": [(.snake, 1)],
            "frog": [(.frog, 1)], "toad": [(.frog, 1)],
            "horse": [(.horse, 1)], "donkey": [(.donkey, 1)], "zebra": [(.horse, 0.6), (.donkey, 0.4)],
            "ungulates": [(.horse, 0.3), (.cow, 0.2), (.goat, 0.2), (.sheep, 0.15), (.donkey, 0.15)],
            "cow": [(.cow, 1)], "pig": [(.pig, 1)], "boar": [(.pig, 1)],
            "sheep": [(.sheep, 1)], "llama": [(.sheep, 0.6), (.goat, 0.4)], "goat": [(.goat, 1)],
            "hedgehog": [(.hedgehog, 1)], "fox": [(.fox, 1)],
            "bear": [(.bear, 1)], "koala": [(.bear, 0.6), (.monkey, 0.4)], "panda": [(.panda, 1)],
            "insect": [(.insect, 1)], "butterfly": [(.insect, 1)], "ladybug": [(.insect, 1)], "bee": [(.insect, 1)],
            "dragonfly": [(.insect, 1)], "moth": [(.insect, 1)], "ant": [(.insect, 1)],
            "caterpillar": [(.insect, 1)], "spider": [(.insect, 1)],
        ]
        for breed in smallBreeds { t[breed] = [(.smallDog, 1)] }
        for breed in largeBreeds { t[breed] = [(.largeDog, 1)] }
        for (breed, parts) in BreedLook.table where parts.species == .dog && t[breed] == nil {
            t[breed] = [(.mediumDog, 1)]
        }
        return t
    }()

    static let smallBreeds = ["chihuahua", "pomeranian", "pug", "dachshund", "jack_russell_terrier", "bichon",
                              "terrier", "corgi", "schnauzer", "poodle"]
    static let largeBreeds = ["saint_bernard", "newfoundland", "bernese_mountain", "rottweiler", "german_shepherd",
                              "husky", "retriever", "doberman", "greyhound", "setter", "weimaraner", "collie",
                              "sheepdog", "irish_wolfhound"]

    /// The three likeliest animals. `recognised` is Vision's cat/dog
    /// recogniser ("Cat"/"Dog") with its confidence, if it found one.
    public static func top(_ labels: [(identifier: String, confidence: Double)],
                           recognised: (identifier: String, confidence: Double)? = nil,
                           count: Int = 3) -> [Guess] {
        var score: [PhotoAnimal: Double] = [:]
        for l in labels {
            guard let animals = Self.labels[l.identifier.lowercased()] else { continue }
            for (animal, weight) in animals { score[animal, default: 0] += l.confidence * weight }
        }
        if let r = recognised {
            switch r.identifier.lowercased() {
            case "cat": score[.cat, default: 0] += r.confidence
            case "dog":
                // Size from the breeds, if any; otherwise medium.
                let sized = [PhotoAnimal.smallDog, .mediumDog, .largeDog].max { (score[$0] ?? 0) < (score[$1] ?? 0) }
                let dog = (score[sized ?? .mediumDog] ?? 0) > 0 ? sized ?? .mediumDog : .mediumDog
                score[dog, default: 0] += r.confidence
            default: break
            }
        }
        let total = score.values.reduce(0, +)
        guard total > 0 else { return [] }
        return score.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.rawValue < $1.key.rawValue }
            .prefix(count)
            .map { Guess(animal: $0.key, percent: max(1, Int(($0.value / total * 100).rounded()))) }
    }
}
