import PetCore
import PetCoreUI
import SwiftUI

/// One pet: animated preview, how it looks in the island, its style, and the
/// button that makes it your pet (the island switches at once).
struct PetDetailView: View {
    let entryID: String
    @Environment(PetLibraryStore.self) private var store
    @Environment(PetActivityController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @AppStorage(AppSettings.Key.mode) private var mode: PetAnimationMode = .timer
    @State private var animation: PetAnimationKind = .happy
    @State private var epoch = Date()
    @State private var editing: PetLibrary.CustomPet?
    @State private var photoEditing: PetLibrary.CustomPet?
    @State private var confirmDelete = false
    @State private var renaming = false
    @State private var newName = ""
    /// Pets from a photo: the original, if it was kept.
    @State private var keptPhoto: CGImage?
    /// Created pets: the `.petpack` to share.
    @State private var packFile: URL?

    var body: some View {
        NavigationStack {
            if let entry = store.entry(id: entryID) {
                ScrollView {
                    content(entry)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
                .background(CandyBackground())
                .navigationTitle(Text(verbatim: entry.name))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            store.update { $0.setFavorite(entry.id, !entry.isFavorite) }
                        } label: {
                            Label("Favourite", systemImage: entry.isFavorite ? "heart.fill" : "heart")
                        }
                        .sensoryFeedback(.selection, trigger: entry.isFavorite)
                    }
                }
                .confirmationDialog(Text("Delete \(entry.name)?"), isPresented: $confirmDelete,
                                    titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { delete(entry) }
                }
                .alert(Text("Rename"), isPresented: $renaming) {
                    TextField(text: $newName) { Text("Name") }
                    Button("Save") { rename(entry) }
                    Button("Cancel", role: .cancel) {}
                }
                .task(id: entry.id) {
                    if let url = PhotoPetPipeline.keptPhotoURL(entry.id), let data = try? Data(contentsOf: url) {
                        keptPhoto = PhotoPetPipeline.photo(from: data)
                    }
                }
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
        .sheet(item: $editing) {
            PetMakerView(pet: $0)
                .hidesCourtyard()
                .environment(store)
                .environment(controller)
        }
        .sheet(item: $photoEditing) {
            PhotoPetEditView(pet: $0)
                .hidesCourtyard()
                .environment(store)
                .environment(controller)
        }
    }

    @ViewBuilder private func content(_ entry: PetLibrary.Entry) -> some View {
        let art = store.artwork(entry)
        let clip = art.clip(animation)
        VStack(spacing: 20) {
            PetStageView(frames: store.images(entry, animation), pixels: art.frameSize, pointsPerPixel: 5,
                         epoch: epoch, framesPerSecond: clip.fps > 1 ? Double(clip.fps) : 2)
                .id("\(entry.id)|\(entry.style.rawValue)|\(animation.rawValue)")
                .frame(height: 180)
                .padding(.top, 8)
            animationRow(entry)
            stylePicker(entry)
            chooseButton(entry)
            IslandPreviewsSection(model: islandModel(entry, art: art))
            if let keptPhoto { photoCard(keptPhoto, entry) }
            if entry.isCustom { customButtons(entry) }
        }
    }

    /// The original photo of a pet made from a photo, kept only when asked.
    private func photoCard(_ image: CGImage, _ entry: PetLibrary.Entry) -> some View {
        Card {
            HStack(spacing: 12) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Original photo").font(.subheadline.weight(.bold))
                    Text("Kept only on this iPhone.").font(.caption)
                }
                .foregroundStyle(Theme.plum)
                Spacer(minLength: 0)
                Button(role: .destructive) {
                    PhotoPetPipeline.forget(entry.id)
                    keptPhoto = nil
                } label: {
                    Label("Delete the photo", systemImage: "trash")
                        .labelStyle(.iconOnly)
                }
            }
        }
    }

    private func animationRow(_ entry: PetLibrary.Entry) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(PetAnimationKind.allCases, id: \.self) { kind in
                    Button {
                        animation = kind
                        epoch = Date()
                    } label: {
                        Text(verbatim: PetText.animationName(kind))
                            .font(.footnote.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(kind == animation ? Color.white : Theme.plum)
                            .background(Capsule().fill(kind == animation ? Theme.rose : Color.white.opacity(0.7)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(kind == animation ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: animation)
    }

    private func stylePicker(_ entry: PetLibrary.Entry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Style")
                .font(.headline)
                .foregroundStyle(Theme.plum)
            Picker(selection: Binding(get: { entry.style }, set: { setStyle($0, entry) })) {
                ForEach(PetRenderStyle.allCases, id: \.self) { style in
                    Text(verbatim: PetNames.style(style)).tag(style)
                }
            } label: {
                Text("Style")
            }
            .pickerStyle(.segmented)
        }
    }

    private func chooseButton(_ entry: PetLibrary.Entry) -> some View {
        let active = entry.id == petID
        return Button {
            petID = entry.id
            Task { await controller.petChanged() }
        } label: {
            if active {
                Label("This is your pet", systemImage: "checkmark.seal.fill")
            } else {
                Label("Choose \(entry.name)", systemImage: "sparkles")
            }
        }
        .buttonStyle(CandyButtonStyle(colors: active ? [Theme.lilac, Theme.sky] : [Theme.blush, Theme.lilac]))
        .disabled(active)
        .sensoryFeedback(.success, trigger: petID)
    }

    private func customButtons(_ entry: PetLibrary.Entry) -> some View {
        HStack(spacing: 12) {
            if entry.pixel != nil || entry.model != nil {
                // A pet from a photo ("Faithful to the photo", "Model + colours"): its own editor.
                Button {
                    if let pet = store.library.custom.first(where: { $0.id == entry.id }) { photoEditing = pet }
                } label: {
                    Label("Edit", systemImage: "paintbrush.pointed.fill")
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("detail.edit")
            } else {
                Button {
                    if let pet = store.library.custom.first(where: { $0.id == entry.id }) { editing = pet }
                } label: {
                    Label("Edit", systemImage: "paintbrush.pointed.fill")
                        .frame(maxWidth: .infinity)
                }
            }
            if let packFile {
                ShareLink(item: packFile) {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("detail.export")
            }
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Label("Delete", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.bordered)
        .font(.subheadline.weight(.bold))
        .task(id: entry) { packFile = BackupCenter.shared.packFile(petID: entry.id) }
    }

    private func islandModel(_ entry: PetLibrary.Entry, art: PetArtwork) -> PetIslandModel {
        PetIslandModel(artwork: art, animation: animation, name: entry.name, caption: PetText.caption(animation),
                       togetherLabel: PetText.together, mode: mode, epoch: epoch, startedAt: epoch,
                       style: entry.style, images: store.islandImages(entry, animation))
    }

    private func setStyle(_ style: PetRenderStyle, _ entry: PetLibrary.Entry) {
        store.update { $0.setStyle(style, for: entry.id) }
        epoch = Date()
        if entry.id == petID { Task { await controller.petChanged() } }
    }

    private func rename(_ entry: PetLibrary.Entry) {
        let name = PetLibrary.cleanName(newName)
        guard !name.isEmpty else { return }
        store.update { library in
            guard var pet = library.custom.first(where: { $0.id == entry.id }) else { return }
            pet.recipe.name = name
            library.save(pet)
        }
        if entry.id == petID { Task { await controller.petChanged() } }
    }

    private func delete(_ entry: PetLibrary.Entry) {
        let wasActive = entry.id == petID
        PhotoPetPipeline.forget(entry.id)
        store.update { $0.delete(id: entry.id) }
        if wasActive {
            petID = BuiltInPets.nuvola.id
            Task { await controller.petChanged() }
        }
        dismiss()
    }
}
