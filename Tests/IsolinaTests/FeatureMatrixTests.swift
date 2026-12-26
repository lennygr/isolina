import Foundation
import PetCore
import Testing

/// Every kind of pet has the same features: every animation with a pose of
/// its own (not the idle fallback), in the three styles, in every island
/// presentation, within the widget's memory and the 4 KB of the Live Activity.
/// A failure names the pet, the animation, the style and the presentation.
@Suite("Feature matrix")
struct FeatureMatrixTests {
    /// One pet of every kind: Nuvola, the 12 gallery pets, the 12 recipe pets,
    /// a Pet Maker pet, a pet from a photo, Achille and Leo, model pets (one with accessories).
    struct Pet: Sendable, CustomTestStringConvertible {
        var kind: String
        var payload: PetPayload
        var custom: PetLibrary.CustomPet?
        var testDescription: String { "\(kind) \(payload.id)" }
    }

    static let pets: [Pet] = {
        var pets = [Pet(kind: "hand-drawn", payload: PetPayload(id: "nuvola", name: "Nuvola", style: .pixelKawaii))]
        // The gallery: drawn by hand like Nuvola.
        for pet in BuiltInPets.gallery {
            pets.append(Pet(kind: "gallery", payload: PetPayload(id: pet.id, name: pet.name, style: .pixelKawaii)))
        }
        for starter in StarterPets.recipes {
            pets.append(Pet(kind: "recipe", payload: payload(id: starter.id, recipe: starter.recipe)))
        }
        let maker = PetRecipe(name: "Biscotto", species: .bunny, body: .slim, ears: .puppy, tail: .fluffy,
                              eyes: .big, cheeks: .blush, mouth: .cat, pattern: .plain,
                              colors: PetColors(fur: 0xF6DDB0, secondary: 0xFFFFFF, accent: 0xFFB8B0),
                              accessories: PetAccessory.allCases)
        let made = PetLibrary.CustomPet(id: "custom-maker01", recipe: maker)
        pets.append(Pet(kind: "pet maker", payload: payload(id: made.id, recipe: maker), custom: made))
        // A pet from a photo: a drawing with no sheet of its own.
        var photo = HouseDogs.leo
        photo.id = "custom-photo01"
        photo.recipe.name = "Foto"
        pets.append(Pet(kind: "photo", payload: payload(id: photo.id, recipe: photo.recipe, pixel: photo.pixel),
                        custom: photo))
        // Achille and Leo: built in, drawn by hand like Nuvola.
        for dog in BuiltInPets.houseDogs {
            pets.append(Pet(kind: "hand-drawn", payload: PetPayload(id: dog.id, name: dog.name, style: .pixelKawaii)))
        }
        // Pets from a species model ("Model + photo colours"): spots, stripes, a fish.
        let looks: [(String, PetSpecies, PhotoModelPet.Spots)] = [("dog_medium_floppy", .dog, .both),
                                                                 ("cat", .cat, .stripes), ("fish", .mochi, .none)]
        for (i, (id, species, spots)) in looks.enumerated() {
            var model = PhotoModels.defaults(id)
            model.spots = spots
            model.fur = 0xC98A4B
            if i == 0 { model.accessories = [.crown, .scarf] }
            let pet = PetLibrary.CustomPet(id: "custom-model0\(i)", recipe: PetRecipe(name: "Modello", species: species),
                                           model: model)
            pets.append(Pet(kind: "model", payload: payload(id: pet.id, recipe: pet.recipe, model: model), custom: pet))
        }
        return pets
    }()

    static func payload(id: String, recipe: PetRecipe, pixel: PixelPet? = nil, model: PhotoModelPet? = nil) -> PetPayload {
        var travelling = recipe
        let name = recipe.name
        travelling.name = ""
        return PetPayload(id: id, name: name, style: .pixelKawaii, recipe: travelling, pixel: pixel, model: model)
    }

    /// The island presentations and the frames each one draws.
    enum Presentation: String, CaseIterable {
        case compact, minimal, expanded, lockScreen, standBy, limitedWidth
        var showsFace: Bool { self == .minimal || self == .limitedWidth }
    }

    /// Decoded images of the clip shown (body and face frames), per widget
    /// render: a share of the widget's 20 MB.
    static let clipBudget = 2_500_000

    static let library: PetLibrary = {
        var library = PetLibrary()
        for pet in pets { if let custom = pet.custom { library.save(custom) } }
        return library
    }()

    @Test(arguments: pets, PetRenderStyle.allCases)
    func everyAnimationEverywhere(pet: Pet, style: PetRenderStyle) throws {
        var payload = pet.payload
        payload.style = style
        let attributes = PetActivityAttributes(petID: payload.id, petName: payload.name, petVersion: 1,
                                               startedAt: .now, channel: .auto, art: nil, showsDiagnostics: false)
        let app = try #require(Self.library.artwork(id: payload.id), "\(pet): no drawing in the app")
        let idle = app.clips[.idle]?.frames ?? []
        for kind in PetAnimationKind.allCases {
            let label = "\(pet) · \(kind.rawValue) · \(style.rawValue)"
            // The app (Library, "What is it doing…", the wandering pet).
            let appClip = try #require(app.clips[kind], "\(label): missing in the app (idle fallback)")
            #expect(appClip.frames.allSatisfy { $0.opaqueBounds != nil }, "\(label): empty frame in the app")
            // (blink is the idle pose with a blink by nature)
            if kind != .idle, kind != .blink {
                #expect(Set(appClip.frames) != Set(idle), "\(label): the idle pose reused")
            }
            // The island, app closed.
            let state = PetActivityAttributes.ContentState(animation: kind, mode: .timer, epoch: .now, pet: payload)
            let size = try JSONEncoder().encode(attributes).count + JSONEncoder().encode(state).count
            #expect(size < 4096, "\(label): payload \(size) bytes")
            let island = PetArtResolver.resolve(attributes, state: state).artwork
            let clip = try #require(island.clips[kind], "\(label): missing in the island (idle fallback)")
            var bytes = 0
            var body = true, face = true
            for frame in clip.frames {
                let styled = PetStyleRenderer.render(frame, palette: island.palette, style: style, roles: island.roles)
                let scale = PetStyleRenderer.scale(style), margin = PetStyleRenderer.margin(style)
                let rect = PixelRect(x: clip.face.x * scale + margin, y: clip.face.y * scale + margin,
                                     width: clip.face.width * scale, height: clip.face.height * scale)
                let faceFrame = styled.cropped(to: rect)
                body = body && Self.isVisible(styled)
                face = face && Self.isVisible(faceFrame)
                bytes += styled.rgba.count + faceFrame.rgba.count
            }
            for presentation in Presentation.allCases {
                #expect(presentation.showsFace ? face : body, "\(label) · \(presentation.rawValue): nothing drawn")
            }
            #expect(bytes <= Self.clipBudget, "\(label): \(bytes) bytes of images")
        }
    }

    /// "The pet's day": every activity (with its object) and the worn things,
    /// on every kind of pet, in the island: drawn, within the budgets.
    @Test(arguments: pets)
    func everyActivity(pet: Pet) throws {
        let attributes = PetActivityAttributes(petID: pet.payload.id, petName: pet.payload.name, petVersion: 1,
                                               startedAt: .now, channel: .auto, art: nil, showsDiagnostics: false)
        let wear: [DayWear] = [.santaHat, .umbrella, .sunglasses, .snow]
        for activity in DayActivity.allCases {
            for style in [PetRenderStyle.pixelKawaii, .claySticker] {
                var payload = pet.payload
                payload.style = style
                let label = "\(pet) · \(activity.rawValue) · \(style.rawValue)"
                let state = PetActivityAttributes.ContentState(animation: activity.animation, mode: .timer,
                                                               epoch: .now, pet: payload, activity: activity,
                                                               wear: wear)
                let size = try JSONEncoder().encode(attributes).count + JSONEncoder().encode(state).count
                #expect(size < 4096, "\(label): payload \(size) bytes")
                let island = PetArtResolver.resolve(attributes, state: state).artwork
                let clip = try #require(island.clips[activity.animation], "\(label): missing in the island")
                var bytes = 0
                for frame in clip.frames {
                    let styled = PetStyleRenderer.render(frame, palette: island.palette, style: style,
                                                         roles: island.roles)
                    #expect(Self.isVisible(styled), "\(label): nothing drawn")
                    bytes += styled.rgba.count * 2
                }
                #expect(bytes <= Self.clipBudget, "\(label): \(bytes) bytes of images")
            }
        }
    }

    static func isVisible(_ frame: StyledFrame) -> Bool {
        stride(from: 3, to: frame.rgba.count, by: 4).contains { frame.rgba[$0] > 0 }
    }
}
