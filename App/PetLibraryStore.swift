import CoreGraphics
import Foundation
import Observation
import PetCore
import PetCoreUI

/// The pet library on disk: `library.json` in the App Group container when
/// there is one (free signing usually has none), else in Documents.
@MainActor @Observable
final class PetLibraryStore {
    static let shared = PetLibraryStore()

    private(set) var library = PetLibrary()
    /// Where the library is saved ("App Group" or "Documents"), for Diagnostics.
    private(set) var location = ""
    private(set) var lastError: String?
    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var artCache: [CacheKey: PetArtwork] = [:]
    @ObservationIgnored private var imageCache: [CacheKey: [CGImage]] = [:]
    @ObservationIgnored private var faceCache: [CacheKey: [CGImage]] = [:]

    /// Exact cache key: a recipe pet is redrawn whenever its recipe changes.
    private struct CacheKey: Hashable {
        var id: String
        var recipe: PetRecipe?
        var pixel: PixelPet? = nil
        var model: PhotoModelPet? = nil
        var style: PetRenderStyle?
        var kind: PetAnimationKind?
        /// Thumbnails: the first frame only.
        var thumbnail = false
        /// "The pet's day": the activity's object and the worn things.
        var activity: DayActivity? = nil
        var wear: [DayWear] = []
    }

    private init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let documentsFile = documents?.appendingPathComponent("library.json")
        if let group = AppGroup.container(writable: true) {
            fileURL = group.url.appendingPathComponent("library.json")
            location = "App Group"
        } else {
            fileURL = documentsFile
            location = "Documents"
        }
        // Saved in Documents before an App Group was available: carry it over.
        let candidates = [fileURL, documentsFile].compactMap { $0 }
        for url in candidates {
            guard let data = try? Data(contentsOf: url) else { continue }
            do {
                library = try PetLibrary.decoded(from: data)
                break
            } catch {
                lastError = error.localizedDescription
            }
        }
        // Achille and Leo are built in now: out of the created pets (same ids, so
        // favourite, style and active pet stay).
        if lastError == nil, library.dropBuiltIns() { save() }
    }

    var entries: [PetLibrary.Entry] { library.entries }

    func entry(id: String) -> PetLibrary.Entry? { library.entry(id: id) }

    /// The pet with `id`, or Nuvola.
    func entryOrDefault(id: String) -> PetLibrary.Entry {
        library.entry(id: id) ?? library.entry(id: BuiltInPets.nuvola.id)!
    }

    func update(_ change: (inout PetLibrary) -> Void) {
        change(&library)
        save()
    }

    private func save() {
        guard let fileURL else { return }
        do {
            try library.encoded().write(to: fileURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: Drawings (cached: the rig draws every frame from the recipe)

    func artwork(_ entry: PetLibrary.Entry) -> PetArtwork {
        let key = CacheKey(id: entry.id, recipe: entry.recipe, pixel: entry.pixel, model: entry.model, style: entry.style)
        if let hit = artCache[key] { return hit }
        // Drawn by hand (Nuvola, Achille, Leo): their sheet before the photo drawing.
        let hand = BuiltInPets.handDrawn(id: entry.id) == nil ? nil
            : BuiltInPets.artwork(id: entry.id, calmFast: PetRig.calmFast(entry.style))
        let model = entry.model.flatMap { PhotoModels.artwork($0, calmFast: PetRig.calmFast(entry.style)) }
        let pixel = entry.pixel.flatMap { $0.sprite == nil ? nil : PixelPetRig.artwork($0) }
        let art = hand ?? model ?? pixel ?? entry.recipe.map { PetRig.artwork($0, calmFast: PetRig.calmFast(entry.style)) }
            ?? BuiltInPets.artwork(id: entry.id)
            ?? PetArtResolver.placeholder
        if artCache.count > 64 { artCache.removeAll() }
        artCache[key] = art
        return art
    }

    /// The frames of `kind` drawn in the pet's style.
    func images(_ entry: PetLibrary.Entry, _ kind: PetAnimationKind) -> [CGImage] {
        islandImages(entry, kind).body
    }

    /// Body and face frames of `kind` for the island presentations (each pose drawn once).
    func islandImages(_ entry: PetLibrary.Entry, _ kind: PetAnimationKind) -> (body: [CGImage], face: [CGImage]) {
        let key = CacheKey(id: entry.id, recipe: entry.recipe, pixel: entry.pixel, model: entry.model, style: entry.style, kind: kind)
        if let body = imageCache[key], let face = faceCache[key] { return (body, face) }
        let art = artwork(entry)
        // Never one pose only in the app (`livened` adds a blink).
        let clip = art.clip(kind).livened(art.roles)
        let drawn = SpriteImage.clipImages(clip.frames, face: clip.face, palette: art.palette, style: entry.style,
                                           roles: art.roles)
        if imageCache.count > 200 {
            imageCache.removeAll()
            faceCache.removeAll()
        }
        imageCache[key] = drawn.body
        faceCache[key] = drawn.face
        return drawn
    }

    /// The first frame of `kind` only (grids and pickers): a whole clip
    /// already drawn is reused, otherwise only that frame is drawn.
    func thumbnail(_ entry: PetLibrary.Entry, _ kind: PetAnimationKind) -> CGImage? {
        let clipKey = CacheKey(id: entry.id, recipe: entry.recipe, pixel: entry.pixel, model: entry.model, style: entry.style, kind: kind)
        if let hit = imageCache[clipKey]?.first { return hit }
        var key = clipKey
        key.thumbnail = true
        if let hit = imageCache[key]?.first { return hit }
        let art = artwork(entry)
        guard let first = art.clip(kind).frames.first,
              let image = SpriteImage.cgImages([first], palette: art.palette, style: entry.style,
                                               roles: art.roles).first else { return nil }
        imageCache[key] = [image]
        return image
    }

    /// Body and face frames of an activity of "the pet's day" (its pose, its
    /// object and the worn things), as the island draws them.
    func dayImages(_ entry: PetLibrary.Entry, _ activity: DayActivity?, wear: [DayWear],
                   kind: PetAnimationKind) -> (body: [CGImage], face: [CGImage]) {
        guard activity != nil || !wear.isEmpty else { return islandImages(entry, kind) }
        let key = CacheKey(id: entry.id, recipe: entry.recipe, pixel: entry.pixel, model: entry.model, style: entry.style, kind: kind,
                           activity: activity, wear: wear)
        if let body = imageCache[key], let face = faceCache[key] { return (body, face) }
        let art = DayDressing.dress(artwork(entry), activity: activity, wear: wear)
        // Never one pose only in the app (`livened` adds a blink).
        let clip = art.clip(kind).livened(art.roles)
        let drawn = SpriteImage.clipImages(clip.frames, face: clip.face, palette: art.palette, style: entry.style,
                                           roles: art.roles)
        if imageCache.count > 200 {
            imageCache.removeAll()
            faceCache.removeAll()
        }
        imageCache[key] = drawn.body
        faceCache[key] = drawn.face
        return drawn
    }
}
