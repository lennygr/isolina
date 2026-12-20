import PetCore
import PetCoreUI
import SwiftUI
import UIKit

/// Pet Maker: pick the parts, the colours and the style; the rig animates the
/// result live, in a fake island too. Saved pets go to the library.
struct PetMakerView: View {
    @Environment(PetLibraryStore.self) private var store
    @Environment(PetActivityController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @State private var pet: PetLibrary.CustomPet
    @State private var style: PetRenderStyle = .pixelKawaii
    @State private var animation: PetAnimationKind = .happy
    @State private var epoch = Date()
    @State private var makeActive = true
    @State private var isNew = true
    @State private var loaded = false
    @State private var thumbs = ThumbnailCache()

    /// "Create from a photo" › Touch up: the edited pet goes back to the
    /// wizard, which saves it after the name.
    private let onDone: ((PetLibrary.CustomPet) -> Void)?

    init(pet: PetLibrary.CustomPet, onDone: ((PetLibrary.CustomPet) -> Void)? = nil) {
        _pet = State(initialValue: pet)
        self.onDone = onDone
    }

    /// A new pet starts as a cream kitten.
    static func starterRecipe() -> PetRecipe {
        PetRecipe(name: "", species: .cat, colors: PetColors(fur: 0xFFF1E6, secondary: 0xFFFFFF, accent: 0xFFB8CD))
    }

    private var recipe: PetRecipe { pet.recipe }
    private var trimmedName: String { PetLibrary.cleanName(pet.recipe.name) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                preview
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        nameField
                        section(Text("Style")) {
                            Picker(selection: $style) {
                                ForEach(PetRenderStyle.allCases, id: \.self) {
                                    Text(verbatim: PetNames.style($0)).tag($0)
                                }
                            } label: {
                                Text("Style")
                            }
                            .pickerStyle(.segmented)
                        }
                        chips(Text("Species"), PetSpecies.allCases.filter { $0 != .other }, PetNames.species,
                              selected: recipe.species) { setSpecies($0) }
                        parts(Text("Body"), PetBody.allCases, PetNames.body, \.body)
                        parts(Text("Ears"), PetEars.allCases, PetNames.ears, \.ears)
                        parts(Text("Tail"), PetTail.allCases, PetNames.tail, \.tail)
                        parts(Text("Fur pattern"), PetPattern.allCases, PetNames.pattern, \.pattern)
                        parts(Text("Eyes"), PetEyes.allCases, PetNames.eyes, \.eyes, face: true)
                        parts(Text("Cheeks"), PetCheeks.allCases, PetNames.cheeks, \.cheeks, face: true)
                        parts(Text("Mouth"), PetMouth.allCases, PetNames.mouth, \.mouth, face: true)
                        parts(Text("Wings"), PetWings.allCases, PetNames.wings, \.wings)
                        accessories
                        colors
                        if onDone == nil {
                            Toggle(isOn: $makeActive) { Text("Make it my pet") }
                                .font(.subheadline.weight(.semibold))
                                .tint(Theme.rose)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            .background(CandyBackground())
            .navigationTitle(isNew ? Text("New pet") : Text(verbatim: trimmedName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
        }
        .environment(\.petLivePreview, true)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            isNew = !store.library.custom.contains { $0.id == pet.id }
            style = store.library.style(of: pet.id)
            makeActive = isNew || pet.id == petID
        }
        .onChange(of: pet.recipe) { epoch = Date() }
        .onChange(of: style) { epoch = Date() }
    }

    // MARK: Preview

    private var preview: some View {
        let drawn = thumbs.clip(recipe, animation, style)
        let art = drawn.art
        let clip = art.clip(animation)
        let frames = drawn.body
        let model = PetIslandModel(artwork: art, animation: animation,
                                   name: trimmedName.isEmpty ? PetNames.species(recipe.species) : trimmedName,
                                   caption: PetText.caption(animation), togetherLabel: PetText.together,
                                   mode: .timer, epoch: epoch, startedAt: epoch, style: style,
                                   images: (drawn.body, drawn.face))
        return VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                PetStageView(frames: frames, pixels: art.frameSize, pointsPerPixel: 3.5, epoch: epoch,
                             framesPerSecond: clip.fps > 1 ? Double(clip.fps) : 2)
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
        }
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private var nameField: some View {
        section(Text("Name")) {
            TextField(text: $pet.recipe.name, prompt: Text("Name your pet")) { Text("Name") }
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.plum)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.75)))
                .onChange(of: pet.recipe.name) { _, name in
                    if name.count > PetLibrary.maxNameLength {
                        pet.recipe.name = String(name.prefix(PetLibrary.maxNameLength))
                    }
                }
        }
    }

    // MARK: Parts

    private func section<Content: View>(_ title: Text, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            title
                .font(.headline)
                .foregroundStyle(Theme.plum)
            content()
        }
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

    private func chips<T: Hashable>(_ title: Text, _ options: [T], _ name: @escaping (T) -> String, selected: T,
                                    set: @escaping (T) -> Void) -> some View {
        section(title) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(options, id: \.self) { option in
                        pill(Text(verbatim: name(option)), on: option == selected) { set(option) }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// A row of options, each drawn on the pet as it is now.
    private func parts<T: Hashable>(_ title: Text, _ options: [T], _ name: @escaping (T) -> String,
                                    _ key: WritableKeyPath<PetRecipe, T>, face: Bool = false) -> some View {
        section(title) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(options, id: \.self) { option in
                        tile(Self.with(recipe, key, option), name: name(option), on: recipe[keyPath: key] == option,
                             face: face) {
                            pet.recipe[keyPath: key] = option
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: recipe[keyPath: key])
        }
    }

    private var accessories: some View {
        section(Text("Accessories")) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(PetAccessory.allCases, id: \.self) { item in
                        let on = recipe.accessories.contains(item)
                        let shown = on ? recipe.accessories : recipe.accessories + [item]
                        tile(Self.with(recipe, \.accessories, shown), name: PetNames.accessory(item), on: on,
                             face: false) {
                            var set = Set(recipe.accessories)
                            if on { set.remove(item) } else { set.insert(item) }
                            pet.recipe.accessories = PetAccessory.allCases.filter { set.contains($0) }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: recipe.accessories)
        }
    }

    /// `recipe` with one part changed.
    static func with<T>(_ recipe: PetRecipe, _ key: WritableKeyPath<PetRecipe, T>, _ value: T) -> PetRecipe {
        var copy = recipe
        copy[keyPath: key] = value
        return copy
    }

    private func tile(_ variant: PetRecipe, name: String, on: Bool, face: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PixelImageView(thumbs.image(variant, face: face),
                               size: face ? CGSize(width: 72, height: 66) : CGSize(width: 64, height: 64))
                    .frame(height: 66)
                Text(verbatim: name)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.plum)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 80)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(on ? Theme.pink.opacity(0.6) : Color.white.opacity(0.7)))
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.rose, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Colours

    private var colors: some View {
        section(Text("Colours")) {
            VStack(alignment: .leading, spacing: 12) {
                colorRow(Text("Fur"), \.fur, [0xFFF1E6, 0xFFE3EC, 0xFFD29A, 0xF7C98B, 0xE9824C, 0xB98361,
                                             0x9EDC8A, 0xA8E6CF, 0xBFD7FF, 0xD9C6FF, 0x4A5C8C, 0x7A7488])
                colorRow(Text("Belly and spots"), \.secondary, [0xFFFFFF, 0xFFF4E2, 0xFFF2C2, 0xF6A96A, 0xC99067,
                                                                0xF7A8D8, 0xEFF8C9, 0xCDE7FF, 0xE6D9FF])
                colorRow(Text("Ears and cheeks"), \.accent, [0xFFB8CD, 0xFFB8B0, 0xFFC2D6, 0xFFB0C8, 0xE9A08A,
                                                             0xFFD3E8, 0xFFCBA8])
                colorRow(Text("Eyes"), \.eye, [0x3A2A4C, 0x2E1F3A, 0x5A3A2A, 0x2C4A6E, 0x3E5A3A, 0x6A2E5A])
                colorRow(Text("Horn, beak and wings"), \.feature, [0xFFD36E, 0xFFB648, 0xC6A8F2, 0xF7A8D8,
                                                                   0xA8E6CF, 0x9FD0FF])
                colorRow(Text("Accessories"), \.item, [0xC9A8F8, 0x9FD8C8, 0xA9C8FF, 0x7FC4FF, 0xFF8DA8,
                                                       0xA6E3C8, 0xFFD36E])
            }
        }
    }

    private func colorRow(_ title: Text, _ key: WritableKeyPath<PetColors, UInt32>, _ swatches: [UInt32]) -> some View {
        let current = recipe.colors[keyPath: key]
        return VStack(alignment: .leading, spacing: 6) {
            title
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum.opacity(0.8))
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(swatches, id: \.self) { value in
                        Button {
                            pet.recipe.colors[keyPath: key] = value
                        } label: {
                            Circle()
                                .fill(Color(hex: value))
                                .frame(width: 34, height: 34)
                                .overlay(Circle().strokeBorder(Theme.plum.opacity(0.15), lineWidth: 1))
                                .overlay {
                                    if value == current {
                                        Circle().strokeBorder(Theme.rose, lineWidth: 3).padding(-4)
                                    }
                                }
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: String(format: "#%06X", value)))
                        .accessibilityAddTraits(value == current ? .isSelected : [])
                    }
                    ColorPicker(selection: Binding(get: { Color(hex: current) },
                                                   set: { pet.recipe.colors[keyPath: key] = $0.rgb24 }),
                                supportsOpacity: false) {
                        title
                    }
                    .labelsHidden()
                    .padding(.leading, 4)
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// A species dresses the pet like its starter (the parts only: name,
    /// colours and accessories stay).
    private func setSpecies(_ species: PetSpecies) {
        var next = recipe
        next.species = species
        if let starter = StarterPets.recipes.first(where: { $0.recipe.species == species })?.recipe {
            next.body = starter.body
            next.ears = starter.ears
            next.tail = starter.tail
            next.eyes = starter.eyes
            next.cheeks = starter.cheeks
            next.mouth = starter.mouth
            next.pattern = starter.pattern
            next.wings = starter.wings
        }
        pet.recipe = next
    }

    // MARK: Save

    private func save() {
        pet.recipe.name = trimmedName
        if let onDone {
            onDone(pet)
            dismiss()
            return
        }
        let saved = pet
        let chosenStyle = style
        store.update { library in
            library.save(saved)
            library.setStyle(chosenStyle, for: saved.id)
        }
        if makeActive || saved.id == petID {
            petID = saved.id
            Task { await controller.petChanged() }
        }
        dismiss()
    }
}

/// Thumbnails of the Pet Maker options and the clip being previewed (the
/// rig draws them once; the soft styles take a few milliseconds a frame).
@MainActor
final class ThumbnailCache {
    private var images: [Thumb: CGImage] = [:]
    private var lastClip: (key: Clip, art: PetArtwork, body: [CGImage], face: [CGImage])?

    private struct Thumb: Hashable {
        var recipe: PetRecipe
        var face: Bool
    }

    private struct Clip: Hashable {
        var recipe: PetRecipe
        var kind: PetAnimationKind
        var style: PetRenderStyle
    }

    func clip(_ recipe: PetRecipe, _ kind: PetAnimationKind,
              _ style: PetRenderStyle) -> (art: PetArtwork, body: [CGImage], face: [CGImage]) {
        let key = Clip(recipe: recipe, kind: kind, style: style)
        if let last = lastClip, last.key == key { return (last.art, last.body, last.face) }
        let art = PetRig.artwork(recipe, calmFast: PetRig.calmFast(style), kinds: [kind])
        let clip = art.clip(kind)
        let drawn = SpriteImage.clipImages(clip.frames, face: clip.face, palette: art.palette, style: style,
                                           roles: art.roles)
        lastClip = (key, art, drawn.body, drawn.face)
        return (art, drawn.body, drawn.face)
    }

    func image(_ recipe: PetRecipe, face: Bool) -> CGImage? {
        let key = Thumb(recipe: recipe, face: face)
        if let hit = images[key] { return hit }
        var frame = PetRig.draw(recipe, RigPose())
        if face { frame = frame.cropped(to: PixelRect(x: 4, y: 3, width: 24, height: 22)) }
        guard let image = SpriteImage.cgImage(frame, palette: PetRig.palette(recipe)) else { return nil }
        if images.count > 600 { images.removeAll() }
        images[key] = image
        return image
    }
}

extension Color {
    /// `0xRRGGBB` of this colour (sRGB).
    var rgb24: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }
}
