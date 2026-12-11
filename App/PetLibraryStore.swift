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

    /// Exact cache key: a recipe pet is redrawn whenever its recipe changes.
    private struct CacheKey: Hashable {
        var id: String
        var recipe: PetRecipe?
        var style: PetRenderStyle?
        var kind: PetAnimationKind?
        var face = false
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
        let key = CacheKey(id: entry.id, recipe: entry.recipe)
        if let hit = artCache[key] { return hit }
        let art = entry.recipe.map { PetRig.artwork($0) } ?? BuiltInPets.artwork(id: entry.id)
            ?? PetArtResolver.placeholder
        if artCache.count > 64 { artCache.removeAll() }
        artCache[key] = art
        return art
    }

    /// The frames of `kind` drawn in the pet's style.
    func images(_ entry: PetLibrary.Entry, _ kind: PetAnimationKind) -> [CGImage] {
        let key = CacheKey(id: entry.id, recipe: entry.recipe, style: entry.style, kind: kind)
        if let hit = imageCache[key] { return hit }
        let art = artwork(entry)
        let images = SpriteImage.cgImages(art.clip(kind).frames, palette: art.palette, style: entry.style,
                                          roles: art.roles)
        if imageCache.count > 400 { imageCache.removeAll() }
        imageCache[key] = images
        return images
    }

    /// Body and face frames of `kind` for the island presentations.
    func islandImages(_ entry: PetLibrary.Entry, _ kind: PetAnimationKind) -> (body: [CGImage], face: [CGImage]) {
        let key = CacheKey(id: entry.id, recipe: entry.recipe, style: entry.style, kind: kind, face: true)
        let art = artwork(entry)
        let face = imageCache[key] ?? SpriteImage.cgImages(art.clip(kind).faceFrames, palette: art.palette,
                                                           style: entry.style, roles: art.roles)
        if imageCache.count > 400 { imageCache.removeAll() }
        imageCache[key] = face
        return (images(entry, kind), face)
    }
}
