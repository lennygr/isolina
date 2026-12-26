import Foundation
import Testing
@testable import PetCore

struct PhotoModelAccessoryTests {
    @Test func accessoriesAreDrawnAndSurviveCoding() throws {
        var pet = PhotoModelPet(model: "cat", fur: 0xFFAA66, belly: 0xFFF4E0, accent: 0xFFB0B0, patch: 0x553322)
        let plain = try #require(PhotoModels.artwork(pet))
        pet.accessories = [.crown, .scarf]
        let worn = try #require(PhotoModels.artwork(pet))
        #expect(worn.clip(.idle).frames.first != plain.clip(.idle).frames.first)
        #expect(worn.availableAnimations == plain.availableAnimations)
        let back = try JSONDecoder().decode(PhotoModelPet.self, from: JSONEncoder().encode(pet))
        #expect(back == pet)
    }
}
