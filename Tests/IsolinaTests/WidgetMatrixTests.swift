import Foundation
import PetCore
import Testing

/// The Home and Lock Screen widgets in the feature matrix: every kind of pet
/// gets a timeline with the routine's changes, each moment drawn by the island's
/// engine within the budgets, the app's file small.
@Suite("Widget matrix")
struct WidgetMatrixTests {
    static func snapshot(_ pet: PetPayload, at now: Date) -> WidgetSnapshot {
        var s = WidgetSnapshot(active: pet)
        s.options = DayOptions()
        s.routine = .standard
        s.written = now
        return s
    }

    @Test(arguments: FeatureMatrixTests.pets)
    func timelineOfEveryPet(pet: FeatureMatrixTests.Pet) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 6)))
        let s = Self.snapshot(pet.payload, at: now)
        let size = try JSONEncoder().encode(s).count
        #expect(size < 16_384, "\(pet): widget file \(size) bytes")
        let steps = WidgetPlan.steps(s, from: now)
        #expect(steps.count >= 3, "\(pet): the routine does not change in the widget (\(steps.count) steps)")
        #expect(steps.first?.at == now)
        let attributes = PetActivityAttributes(petID: pet.payload.id, petName: pet.payload.name, petVersion: 1,
                                               startedAt: now, channel: .auto, art: nil, showsDiagnostics: false)
        for step in steps {
            let label = "\(pet) · \(step.activity.rawValue)"
            let state = PetActivityAttributes.ContentState(animation: step.animation, mode: .timer, epoch: now,
                                                           pet: pet.payload, activity: step.activity,
                                                           wear: step.wear.isEmpty ? nil : step.wear)
            let art = PetArtResolver.resolve(attributes, state: state).artwork
            let clip = try #require(art.clips[step.animation], "\(label): missing in the widget")
            var bytes = 0
            for frame in clip.frames {
                let styled = PetStyleRenderer.render(frame, palette: art.palette, style: pet.payload.style,
                                                     roles: art.roles)
                #expect(FeatureMatrixTests.isVisible(styled), "\(label): nothing drawn")
                bytes += styled.rgba.count * 2
            }
            #expect(bytes <= FeatureMatrixTests.clipBudget, "\(label): \(bytes) bytes of images")
        }
    }

    @Test func appDecisionHoldsThenRoutine() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        var s = Self.snapshot(FeatureMatrixTests.pets[0].payload, at: now)
        s.now = WidgetStep(at: now, DayDecision(activity: .dancing, reason: .music, until: nil, wear: []))
        let steps = WidgetPlan.steps(s, from: now)
        #expect(steps.first?.activity == .dancing)
        // A signal holds for an hour at most, then the routine takes over.
        #expect(steps.count > 1)
        #expect(steps[1].at <= now.addingTimeInterval(3600))
        #expect(steps[1].activity != .dancing)
        // No app file (no App Group): one idle moment.
        #expect(WidgetPlan.steps(.fallback, from: now).count == 1)
    }
}
