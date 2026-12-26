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

    /// Without the App Group the widget reads the island: every kind of pet
    /// (photo, Pet Maker, model, built in) with its pose, activity and
    /// clothes, then the routine's changes worked out in the widget.
    @Test(arguments: FeatureMatrixTests.pets)
    func timelineFromTheIsland(pet: FeatureMatrixTests.Pet) throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let attributes = PetActivityAttributes(petID: "nuvola", petName: "Nuvola", petVersion: 1, startedAt: now,
                                               channel: .auto, art: nil, showsDiagnostics: false)
        let state = PetActivityAttributes.ContentState(animation: .dance, mode: .timer, epoch: now, pet: pet.payload,
                                                       activity: .dancing, wear: [.sunglasses],
                                                       routine: WidgetRoutine.pack(.standard, on: true))
        let s = WidgetSnapshot(island: attributes, state: state, staleDate: nil, at: now)
        let steps = WidgetPlan.steps(s, from: now)
        let first = try #require(steps.first)
        #expect(s.pet(id: nil) == pet.payload, "\(pet): not the island's pet")
        #expect(first.activity == .dancing && first.wear == [.sunglasses])
        #expect(first.quiet == true, "\(pet): a reason the island did not give")
        #expect(steps.count > 1, "\(pet): the routine does not change")
        #expect(steps[1].at <= now.addingTimeInterval(3600))
        let drawn = PetActivityAttributes.ContentState(animation: first.animation, mode: s.mode, epoch: now,
                                                       pet: s.pet(id: nil), activity: first.activity, wear: first.wear)
        let art = PetArtResolver.resolve(attributes, state: drawn).artwork
        #expect(art.clips[.dance] != nil, "\(pet): dance missing in the widget")
        // A built-in pet chosen in the widget goes over the island's.
        #expect(s.pet(id: "custom-leo").id == "custom-leo")
        // "Active pet" without an App Group: the island's state as the extension
        // keeps it (widget.island, its own storage) reads back the same.
        let kept = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(s))
        let again = try #require(WidgetPlan.steps(kept, from: now).first)
        #expect(kept.pet(id: nil) == pet.payload, "\(pet): the kept island lost its pet")
        #expect(again.activity == .dancing && again.wear == [.sunglasses] && again.quiet == true)
    }

    /// The routine in the island's state: a few numbers, read back the same.
    @Test func routineRoundTrip() throws {
        let routine = DayRoutine(weekday: .init(wake: 400, bed: 1380, lunch: 770),
                                 weekend: .init(wake: 600, bed: 1430, lunch: 800), partyNights: false)
        let back = try #require(WidgetRoutine.unpack(WidgetRoutine.pack(routine, on: false)))
        #expect(back.routine == routine && !back.on)
        #expect(WidgetRoutine.unpack([1, 2]) == nil)
        // The day off: the island's pose only, no routine.
        let attributes = PetActivityAttributes(petID: "custom-achille", petName: "Achille", petVersion: 1,
                                               startedAt: .now, channel: .auto, art: nil, showsDiagnostics: false)
        let state = PetActivityAttributes.ContentState(animation: .happy, mode: .timer, epoch: .now)
        let s = WidgetSnapshot(island: attributes, state: state, staleDate: nil)
        #expect(s.active.id == "custom-achille" && s.active.name == "Achille")
        #expect(WidgetPlan.steps(s, from: .now).map(\.animation) == [.happy])
    }
}
