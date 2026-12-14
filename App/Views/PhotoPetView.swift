import ImagePlayground
import PetCore
import PetCoreUI
import PhotosUI
import SwiftUI

/// A pet from a photo, made on this iPhone: choose or take a photo, Vision
/// cuts the animal out, then one of three ways, in this order:
/// * look-alike (recommended, always cute): a Pet Maker recipe with the
///   photo's species, colours and markings;
/// * pixelate: the photo itself, shrunk into the sprites' grid, with an
///   outline, kawaii eyes and animations made from it;
/// * cartoon: Image Playground redraws the photo, then it is pixelated
///   (only where Image Playground is available).
/// The photo is not kept unless asked.
struct PhotoPetView: View {
    enum Mode: CaseIterable, Identifiable, Hashable {
        case lookAlike, pixelate, cartoon
        var id: Self { self }
    }

    /// The pet made from the photo, before it has a name.
    struct Made: Equatable {
        var recipe: PetRecipe
        var pixel: PixelPet?
    }

    @Environment(PetLibraryStore.self) private var store
    @Environment(PetActivityController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @State private var mode: Mode
    @State private var item: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showPlayground = false
    @State private var working = false
    @State private var failure: LocalizedStringKey?
    @State private var photo: PhotoPetPipeline.Cutout?
    @State private var cartoon: PhotoPetPipeline.Cutout?
    /// The photo file, in memory only: written only with "Keep the original photo".
    @State private var photoData: Data?
    @State private var species: PetSpecies = .cat
    @State private var made: Made?
    @State private var name = ""
    @State private var keepPhoto = false
    @State private var animation: PetAnimationKind = .happy
    @State private var epoch = Date()
    @State private var drawings = PhotoPreviewCache()

    init(mode: Mode) {
        _mode = State(initialValue: mode)
    }

    private var modes: [Mode] { supportsImagePlayground ? Mode.allCases : [.lookAlike, .pixelate] }
    private var cleanName: String {
        let typed = PetLibrary.cleanName(name)
        return typed.isEmpty ? PetLibrary.cleanName(PetNames.species(species)) : typed
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                preview
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        sources
                        if photo != nil {
                            modePicker
                            speciesPicker
                            nameField
                            Toggle(isOn: $keepPhoto) { Text("Keep the original photo") }
                                .font(.subheadline.weight(.semibold))
                                .tint(Theme.rose)
                            saveButtons
                        }
                        Text("The photo is processed only on this iPhone and is not kept, unless you ask.")
                            .font(.footnote)
                            .foregroundStyle(Theme.plum.opacity(0.6))
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            .background(CandyBackground())
            .navigationTitle(Text("Pet from a photo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .environment(\.petLivePreview, true)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task { await load { try await picked.loadTransferable(type: Data.self) } }
        }
        .onChange(of: mode) { _, newMode in
            if newMode == .cartoon && cartoon == nil && photo != nil {
                showPlayground = true
            }
            remake()
        }
        .onChange(of: species) { remake() }
        .task {
            // UI tests (CI): a synthetic cut-out cat instead of a photo.
            guard photo == nil, UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestPhotoPet) else { return }
            photo = PhotoPetPipeline.Cutout(image: PetActivityController.sampleCat(), photo: nil, species: .cat,
                                            eyes: [])
            remake()
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in
                showCamera = false
                if let data { Task { await load { data } } }
            }
            .ignoresSafeArea()
        }
        .imagePlaygroundSheet(isPresented: $showPlayground,
                              concepts: [.text(PetNames.species(species))],
                              sourceImage: photo?.photo.map { Image(decorative: $0, scale: 1) },
                              onCompletion: { url in Task { await loadCartoon(url) } },
                              onCancellation: { if cartoon == nil { mode = .pixelate } })
    }

    // MARK: Preview

    private var preview: some View {
        VStack(spacing: 10) {
            if let made {
                let drawn = drawings.clip(made, animation)
                let model = PetIslandModel(artwork: drawn.art, animation: animation, name: cleanName,
                                           caption: PetText.caption(animation), togetherLabel: PetText.together,
                                           mode: .timer, epoch: epoch, startedAt: epoch,
                                           images: (drawn.body, drawn.face))
                HStack(alignment: .center, spacing: 14) {
                    PetStageView(frames: drawn.body, pixels: drawn.art.frameSize, pointsPerPixel: 3.5, epoch: epoch,
                                 framesPerSecond: drawn.fps > 1 ? Double(drawn.fps) : 2)
                        .id("\(epoch.timeIntervalSince1970)")
                        .frame(width: 112, height: 112)
                    IslandMock(.compact, model: model)
                        .scaleEffect(0.8)
                        .frame(width: 200, height: 40)
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(PetAnimationKind.allCases, id: \.self) { kind in
                            pill(Text(verbatim: PetText.animationName(kind)), on: kind == animation) {
                                animation = kind
                                epoch = Date()
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
            } else {
                VStack(spacing: 8) {
                    if working {
                        ProgressView()
                        Text("Looking for your pet in the photo…")
                    } else {
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(Theme.rose)
                        Text("Choose a photo of your pet")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum)
                .frame(height: 112)
            }
            if let failure {
                Text(failure)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.rose)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    // MARK: Controls

    private var sources: some View {
        let first = photo == nil
        return HStack(spacing: 10) {
            PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .compatible) {
                Group {
                    if first {
                        Label("Choose a photo", systemImage: "photo.on.rectangle")
                    } else {
                        Label("Another photo", systemImage: "photo.on.rectangle")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            if CameraPicker.isAvailable {
                Button { showCamera = true } label: {
                    Label("Take a photo", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .buttonStyle(CandyButtonStyle())
        .disabled(working)
    }

    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How should it look?")
                .font(.headline)
                .foregroundStyle(Theme.plum)
            ForEach(modes) { option in
                Button { mode = option } label: {
                    HStack(spacing: 10) {
                        Image(systemName: icon(option))
                            .font(.title3)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(title(option)).font(.subheadline.weight(.bold))
                                if option == .lookAlike {
                                    Text("Recommended")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.pink.opacity(0.6)))
                                }
                            }
                            Text(detail(option))
                                .font(.caption)
                                .foregroundStyle(Theme.plum.opacity(0.7))
                        }
                        Spacer(minLength: 0)
                        if option == mode {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.rose)
                        }
                    }
                    .foregroundStyle(Theme.plum)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(option == mode ? Theme.pink.opacity(0.45) : Color.white.opacity(0.7)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == mode ? .isSelected : [])
                .accessibilityIdentifier("photo.mode.\(option)")
            }
        }
        .sensoryFeedback(.selection, trigger: mode)
    }

    private var speciesPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Species")
                .font(.headline)
                .foregroundStyle(Theme.plum)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(PetSpecies.allCases.filter { $0 != .other }, id: \.self) { option in
                        pill(Text(verbatim: PetNames.species(option)), on: option == species) { species = option }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Name")
                .font(.headline)
                .foregroundStyle(Theme.plum)
            TextField(text: $name, prompt: Text(verbatim: PetNames.species(species))) { Text("Name") }
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.plum)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.75)))
                .onChange(of: name) { _, typed in
                    if typed.count > PetLibrary.maxNameLength { name = String(typed.prefix(PetLibrary.maxNameLength)) }
                }
        }
    }

    private var saveButtons: some View {
        VStack(spacing: 10) {
            Button { save(makeMine: true) } label: {
                Label("Make it my pet", systemImage: "sparkles")
            }
            .buttonStyle(CandyButtonStyle())
            Button { save(makeMine: false) } label: {
                Text("Save to the library")
                    .font(.headline)
                    .foregroundStyle(Theme.rose)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
        }
        .disabled(made == nil || working)
    }

    private func pill(_ label: Text, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label
                .font(.footnote.weight(.bold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(on ? Color.white : Theme.plum)
                .background(Capsule().fill(on ? Theme.rose : Color.white.opacity(0.7)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func title(_ mode: Mode) -> LocalizedStringKey {
        switch mode {
        case .lookAlike: "Look-alike"
        case .pixelate: "Pixelate"
        case .cartoon: "Make it a cartoon"
        }
    }

    private func detail(_ mode: Mode) -> LocalizedStringKey {
        switch mode {
        case .lookAlike: "A kawaii pet with its species, colours and markings."
        case .pixelate: "Your photo in pixels, with big shiny eyes."
        case .cartoon: "Image Playground draws it first, then it becomes pixels."
        }
    }

    private func icon(_ mode: Mode) -> String {
        switch mode {
        case .lookAlike: "heart.text.square.fill"
        case .pixelate: "square.grid.3x3.fill"
        case .cartoon: "paintbrush.pointed.fill"
        }
    }

    // MARK: Work

    private func load(_ read: @escaping () async throws -> Data?) async {
        working = true
        failure = nil
        defer { working = false }
        do {
            guard let data = try await read(), let image = PhotoPetPipeline.photo(from: data) else {
                failure = "This photo cannot be read."
                return
            }
            let cut = try await PhotoPetPipeline.cutout(image)
            photoData = data
            photo = cut
            cartoon = nil
            if let found = cut.species { species = found }
            if mode == .cartoon { showPlayground = true }
            remake()
        } catch {
            failure = "No pet found in this photo: try one where it is well in view."
        }
    }

    private func loadCartoon(_ url: URL) async {
        working = true
        failure = nil
        defer { working = false }
        guard let data = try? Data(contentsOf: url), let image = PhotoPetPipeline.photo(from: data),
              let cut = try? await PhotoPetPipeline.cutout(image) else {
            failure = "The cartoon could not be turned into pixels: try again or pixelate the photo."
            return
        }
        cartoon = cut
        remake()
    }

    /// The pet of the current photo, mode and species.
    private func remake() {
        let source = mode == .cartoon ? cartoon : photo
        guard let source, let look = PhotoLook.analyze(source.image) else {
            made = nil
            return
        }
        let recipe = PhotoLook.recipe(species: species, analysis: look, name: "")
        if mode == .lookAlike {
            made = Made(recipe: recipe, pixel: nil)
            failure = nil
        } else if let pixel = PhotoPixelizer.pixelate(source.image, species: species, eyes: source.eyes) {
            made = Made(recipe: recipe, pixel: pixel)
            failure = nil
        } else {
            made = nil
            failure = "This photo cannot be pixelated: try the look-alike."
        }
        epoch = Date()
    }

    private func save(makeMine: Bool) {
        guard let made else { return }
        var recipe = made.recipe
        recipe.name = cleanName
        let pet = PetLibrary.CustomPet(recipe: recipe, pixel: made.pixel)
        store.update { $0.save(pet) }
        if keepPhoto, let photoData { PhotoPetPipeline.keep(photoData, for: pet.id) }
        if makeMine {
            petID = pet.id
            Task { await controller.petChanged() }
        }
        dismiss()
    }
}

/// The preview's frames, drawn once per pet and animation.
@MainActor
final class PhotoPreviewCache {
    private var last: (key: Key, value: Drawn)?

    struct Drawn {
        var art: PetArtwork
        var body: [CGImage]
        var face: [CGImage]
        var fps: Int
    }

    private struct Key: Equatable {
        var made: PhotoPetView.Made
        var kind: PetAnimationKind
    }

    func clip(_ made: PhotoPetView.Made, _ kind: PetAnimationKind) -> Drawn {
        let key = Key(made: made, kind: kind)
        if let last, last.key == key { return last.value }
        let art = made.pixel.flatMap { $0.sprite == nil ? nil : PixelPetRig.artwork($0) }
            ?? PetRig.artwork(made.recipe, kinds: [kind])
        let clip = art.clip(kind)
        let drawn = SpriteImage.clipImages(clip.frames, face: clip.face, palette: art.palette, style: .pixelKawaii,
                                           roles: art.roles)
        let value = Drawn(art: art, body: drawn.body, face: drawn.face, fps: clip.fps)
        last = (key, value)
        return value
    }
}
