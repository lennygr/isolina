import PetCore
import PetCoreUI
import SwiftUI

/// "Edit" for a pet from a photo. "Model + colours": colours by zone, spots,
/// the model's build and ears, another animal, accessories. "Faithful to the
/// photo": the 32 x 32 pixel editor. For both: style, name, every pose seen
/// while editing, Undo, "Restore as it was" and Save (then the island, the
/// wandering pet, the widgets and the day use it).
struct PhotoPetEditView: View {
    let original: PetLibrary.CustomPet
    @Environment(PetLibraryStore.self) private var store
    @Environment(PetActivityController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @State private var draft: PetLibrary.CustomPet
    @State private var style: PetRenderStyle = .pixelKawaii
    @State private var history: [Snapshot] = []
    @State private var undoing = false
    @State private var poses: [(kind: PetAnimationKind, frames: [CGImage])] = []
    @State private var epoch = Date()

    struct Snapshot: Equatable {
        var pet: PetLibrary.CustomPet
        var style: PetRenderStyle
    }

    init(pet: PetLibrary.CustomPet) {
        original = pet
        _draft = State(initialValue: pet)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    posesStrip
                    nameField
                    stylePicker
                    if draft.model != nil {
                        modelEditor
                    } else if draft.pixel != nil {
                        PixelEditorView(pet: Binding(get: { draft.pixel ?? original.pixel! },
                                                     set: { draft.pixel = $0 }))
                    }
                    Button(role: .destructive) {
                        draft = original
                        style = store.library.style(of: original.id)
                    } label: {
                        Label("Restore as it was", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(Snapshot(pet: draft, style: style)
                        == Snapshot(pet: original, style: store.library.style(of: original.id)))
                    .accessibilityIdentifier("edit.restore")
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background(CandyBackground())
            .navigationTitle(Text("Edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Save") { save() }
                        .accessibilityIdentifier("edit.save")
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        guard let last = history.popLast() else { return }
                        undoing = true
                        draft = last.pet
                        style = last.style
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(history.isEmpty)
                    .accessibilityIdentifier("edit.undo")
                }
            }
        }
        .onAppear { style = store.library.style(of: original.id) }
        .onChange(of: Snapshot(pet: draft, style: style)) { old, _ in
            if undoing { undoing = false } else { history.append(old) }
        }
        .task(id: Snapshot(pet: draft, style: style)) { drawPoses() }
    }

    // MARK: Poses

    /// Every animation of the pet as it is now, small and animated.
    private var posesStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(poses, id: \.kind) { pose in
                    VStack(spacing: 4) {
                        PetStageView(frames: pose.frames, pixels: PixelSize(width: 32, height: 32), pointsPerPixel: 2.5,
                                     epoch: epoch, framesPerSecond: 2, calm: true)
                            .frame(width: 80, height: 80)
                        Text(verbatim: PetText.animationName(pose.kind))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.plum)
                    }
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.7)))
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("edit.poses")
    }

    private func drawPoses() {
        let art: PetArtwork? = if let model = draft.model {
            PhotoModels.artwork(model, calmFast: PetRig.calmFast(style))
        } else if let pixel = draft.pixel {
            PixelPetRig.artwork(pixel)
        } else {
            nil
        }
        guard let art else { return }
        poses = art.availableAnimations.map { kind in
            let clip = art.clip(kind).livened(art.roles)
            return (kind, SpriteImage.cgImages(clip.frames, palette: art.palette, style: style, roles: art.roles))
        }
    }

    // MARK: Name and style

    private var nameField: some View {
        TextField(text: Binding(get: { draft.recipe.name },
                                set: { draft.recipe.name = String($0.prefix(PetLibrary.maxNameLength)) })) {
            Text("Name")
        }
        .font(.title3.weight(.bold))
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.8)))
        .accessibilityIdentifier("edit.name")
    }

    private var stylePicker: some View {
        Picker(selection: $style) {
            ForEach(PetRenderStyle.allCases, id: \.self) { s in
                Text(verbatim: PetNames.style(s)).tag(s)
            }
        } label: {
            Text("Style")
        }
        .pickerStyle(.segmented)
    }

    // MARK: Model + colours

    private var modelEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            section("Animal") {
                ForEach(Self.bases, id: \.self) { base in
                    pill(Text(verbatim: Self.baseName(base)), on: Self.base(of: draft.model?.model) == base) {
                        draft.model?.model = base == "dog" ? Self.dog(size: "medium", ears: "floppy") : base
                    }
                    .accessibilityIdentifier("edit.animal.\(base)")
                }
            }
            if let model = draft.model?.model, model.hasPrefix("dog_") {
                let parts = model.split(separator: "_").map(String.init)
                section("Build") {
                    ForEach(["small", "medium", "large"], id: \.self) { size in
                        pill(Text(Self.sizeName(size)), on: parts[1] == size) {
                            draft.model?.model = Self.dog(size: size, ears: parts[2])
                        }
                    }
                }
                section("Ears") {
                    ForEach(["erect", "floppy", "long"], id: \.self) { ears in
                        pill(Text(Self.earsName(ears)), on: parts[2] == ears) {
                            draft.model?.model = Self.dog(size: parts[1], ears: ears)
                        }
                    }
                }
            }
            colour("Fur", \.fur)
            colour("Belly", \.belly)
            colour("Ears and beak", \.accent)
            colour("Spots colour", \.patch)
            colour("Eyes", \.eyes)
            section("Where the spots are") {
                ForEach(PhotoModelPet.Spots.allCases, id: \.self) { option in
                    pill(Text(Self.spotsName(option)), on: draft.model?.spots == option) { draft.model?.spots = option }
                }
            }
            section("Accessories") {
                ForEach(PixelPet.wearable, id: \.self) { item in
                    let on = draft.model?.accessories?.contains(item) == true
                    pill(Text(verbatim: PetNames.accessory(item)), on: on) {
                        var worn = draft.model?.accessories ?? []
                        if on { worn.removeAll { $0 == item } } else { worn.append(item) }
                        draft.model?.accessories = worn.isEmpty ? nil : worn
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.7)))
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.plum)
            ScrollView(.horizontal) {
                HStack(spacing: 6) { content() }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func pill(_ label: Text, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label
                .font(.footnote.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(on ? Color.white : Theme.plum)
                .background(Capsule().fill(on ? Theme.rose : Color.white.opacity(0.8)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func colour(_ title: LocalizedStringKey, _ key: WritableKeyPath<PhotoModelPet, UInt32>) -> some View {
        ColorPicker(selection: Binding<CGColor>(
            get: { PhotoPetView.cgColor(draft.model?[keyPath: key] ?? 0x888888) },
            set: { new in if let hex = PhotoPetView.hex(new) { draft.model?[keyPath: key] = hex } }
        ), supportsOpacity: false) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum)
        }
    }

    // MARK: Models

    /// "dog" for the nine dogs, then the other models.
    static var bases: [String] { ["dog"] + PhotoModels.ids.filter { !$0.hasPrefix("dog_") } }

    static func base(of model: String?) -> String? {
        guard let model else { return nil }
        return model.hasPrefix("dog_") ? "dog" : model
    }

    static func dog(size: String, ears: String) -> String { "dog_\(size)_\(ears)" }

    /// The name of a model: the first animal that uses it.
    static func baseName(_ base: String) -> String {
        if base == "dog" { return PetNames.animal(.mediumDog) }
        let animal = PhotoAnimal.allCases.first { PhotoModels.model(for: $0) == base }
        return animal.map { PetNames.animal($0) } ?? base
    }

    static func sizeName(_ size: String) -> LocalizedStringKey {
        switch size {
        case "small": "Small"
        case "large": "Large"
        default: "Medium"
        }
    }

    static func earsName(_ ears: String) -> LocalizedStringKey {
        switch ears {
        case "erect": "Pointed"
        case "long": "Long-eared"
        default: "Floppy"
        }
    }

    static func spotsName(_ spots: PhotoModelPet.Spots) -> LocalizedStringKey {
        switch spots {
        case .none: "No spots"
        case .head: "On the head"
        case .body: "On the body"
        case .both: "Head and body"
        case .stripes: "Stripes"
        }
    }

    // MARK: Save

    private func save() {
        var pet = draft
        let name = PetLibrary.cleanName(pet.recipe.name)
        pet.recipe.name = name.isEmpty ? original.recipe.name : name
        store.update { library in
            library.save(pet)
            library.setStyle(style, for: pet.id)
        }
        if pet.id == petID { Task { await controller.petChanged() } }
        dismiss()
    }
}
