import CoreGraphics
import Foundation
import Testing
import PetCore
@testable import PetCoreUI

@Suite("Island model")
struct IslandModelTests {
    /// The Live Activity's lively clips (2 fps, 4 frames) still play with the
    /// fast timer masks: half the masked layers of the app's 4 fps.
    @Test(arguments: [false, true])
    func livelyClipsPlayFast(slow: Bool) throws {
        let recipe = try #require(StarterPets.recipe(id: "scintilla"))
        let art = PetRig.artwork(recipe, kinds: [.run], slow: slow)
        let now = Date()
        let model = PetIslandModel(artwork: art, animation: .run, name: "Scintilla", caption: "", togetherLabel: "",
                                   mode: .timer, epoch: now, startedAt: now)
        #expect(model.fps == (slow ? TimerMaskSchedule.islandFastRate : TimerMaskSchedule.fastRate))
        #expect(model.body.count == (slow ? 4 : 8) && model.face.count == model.body.count)
        #expect(model.bodyInput(pointsPerPixel: 1).isFast)
    }
}
