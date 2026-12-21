import Testing
@testable import PetCore

struct SpeciesGuessTests {
    @Test func topThreeWithPercentages() {
        let g = SpeciesGuess.top([(identifier: "rabbit", confidence: 0.7), (identifier: "rodent", confidence: 0.4),
                                  (identifier: "animal", confidence: 0.9)])
        #expect(g.count == 3)
        #expect(g.first?.animal == .rabbit)
        #expect(g.contains { $0.animal == .hamster })
        #expect(g.map(\.percent).reduce(0, +) <= 101)
    }

    @Test func neverCatByDefault() {
        #expect(SpeciesGuess.top([]).isEmpty)
        #expect(SpeciesGuess.top([(identifier: "grass", confidence: 0.9), (identifier: "outdoor", confidence: 0.8)]).isEmpty)
    }

    @Test func breedsNameTheDogSize() {
        #expect(SpeciesGuess.top([(identifier: "chihuahua", confidence: 0.6)]).first?.animal == .smallDog)
        #expect(SpeciesGuess.top([(identifier: "retriever", confidence: 0.6)]).first?.animal == .largeDog)
        #expect(SpeciesGuess.top([(identifier: "beagle", confidence: 0.6)]).first?.animal == .mediumDog)
        // The recogniser's "Dog" follows the breed's size.
        let g = SpeciesGuess.top([(identifier: "husky", confidence: 0.3)], recognised: (identifier: "Dog", confidence: 0.9))
        #expect(g.first?.animal == .largeDog)
    }

    @Test func acceptanceAnimalsAreReachable() {
        let cases: [(String, PhotoAnimal)] = [("dog", .mediumDog), ("cat", .cat), ("rabbit", .rabbit),
                                              ("hamster", .hamster), ("sparrow", .smallBird), ("tortoise", .turtle)]
        for (label, animal) in cases {
            #expect(SpeciesGuess.top([(identifier: label, confidence: 0.5)]).contains { $0.animal == animal })
        }
    }

    @Test func familiesAndDrawnSpecies() {
        #expect(PhotoAnimal.parrot.family == .bird)
        #expect(PhotoAnimal.snake.family == .reptile)
        #expect(PhotoAnimal.guineaPig.species == .hamster)
        #expect(PhotoAnimal.cow.species == .bear)
        #expect(PhotoAnimal.allCases.allSatisfy { $0.species != .other })
    }
}
