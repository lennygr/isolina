import ImagePlayground
import PetCore
import PetCoreUI
import SwiftUI

/// Every pet: built-in ones and the ones made with the Pet Maker. Choosing a
/// pet switches the island at once.
struct LibraryView: View {
    @Environment(PetLibraryStore.self) private var store
    @Environment(PetActivityController.self) private var controller
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @State private var styleFilter: PetRenderStyle?
    @State private var speciesFilter: PetSpecies?
    @State private var favoritesOnly = false
    @State private var selected: PetLibrary.Entry?
    @State private var making: PetLibrary.CustomPet?
    @State private var photoMode: PhotoPetView.Mode?
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground

    private var filtered: [PetLibrary.Entry] {
        store.entries.filter { entry in
            (styleFilter == nil || entry.style == styleFilter)
                && (speciesFilter == nil || entry.species == speciesFilter)
                && (!favoritesOnly || entry.isFavorite)
        }
    }

    private var speciesPresent: [PetSpecies] {
        let present = Set(store.entries.map(\.species))
        return PetSpecies.allCases.filter { present.contains($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    createSection
                    filters
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 12)], spacing: 12) {
                        ForEach(filtered) { card($0) }
                    }
                    if filtered.isEmpty {
                        Text("No pets here yet.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.plum.opacity(0.6))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(CandyBackground())
            .navigationTitle(Text("Library"))
            .sheet(item: $selected) { entry in
                PetDetailView(entryID: entry.id)
                    .environment(store)
                    .environment(controller)
                    .environment(\.petLivePreview, true)
            }
            .sheet(item: $making) { pet in
                PetMakerView(pet: pet)
                    .environment(store)
                    .environment(controller)
            }
            .onAppear {
                // UI tests (CI): straight to "Pet from a photo".
                if UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestPhotoPet) && photoMode == nil {
                    photoMode = .pixelate
                }
            }
            .sheet(item: $photoMode) { mode in
                PhotoPetView(mode: mode)
                    .environment(store)
                    .environment(controller)
            }
        }
    }

    /// Create: the Pet Maker, then a pet from a photo in three ways (the
    /// cartoon only where Image Playground is available).
    private var createSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Create")
                .font(.title3.weight(.heavy))
                .foregroundStyle(Theme.plum)
            newPetButton
            Text("From a photo")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.plum.opacity(0.75))
                .padding(.top, 4)
            HStack(spacing: 8) {
                photoTile(.lookAlike, "Look-alike", "heart.text.square.fill", recommended: true)
                photoTile(.pixelate, "Pixelate", "square.grid.3x3.fill")
                if supportsImagePlayground {
                    photoTile(.cartoon, "Make it a cartoon", "paintbrush.pointed.fill")
                }
            }
        }
    }

    private func photoTile(_ mode: PhotoPetView.Mode, _ title: LocalizedStringKey, _ icon: String,
                           recommended: Bool = false) -> some View {
        Button { photoMode = mode } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(Theme.rose)
                Text(title)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.plum)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if recommended {
                    Text("Recommended")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.plum)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.pink.opacity(0.6)))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 86)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.7)))
        }
        .buttonStyle(.plain)
    }

    private var newPetButton: some View {
        Button {
            making = PetLibrary.CustomPet(recipe: PetMakerView.starterRecipe())
        } label: {
            Label("Make a new pet", systemImage: "wand.and.stars")
        }
        .buttonStyle(CandyButtonStyle())
        .padding(.top, 8)
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip(Text("All"), on: styleFilter == nil && speciesFilter == nil && !favoritesOnly) {
                        styleFilter = nil
                        speciesFilter = nil
                        favoritesOnly = false
                    }
                    chip(Label("Favourites", systemImage: "heart.fill"), on: favoritesOnly) { favoritesOnly.toggle() }
                    ForEach(PetRenderStyle.allCases, id: \.self) { style in
                        chip(Text(verbatim: PetNames.style(style)), on: styleFilter == style) {
                            styleFilter = styleFilter == style ? nil : style
                        }
                    }
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(speciesPresent, id: \.self) { species in
                        chip(Text(verbatim: PetNames.species(species)), on: speciesFilter == species) {
                            speciesFilter = speciesFilter == species ? nil : species
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: filtered.map(\.id))
    }

    private func chip<Content: View>(_ label: Content, on: Bool, action: @escaping () -> Void) -> some View {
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

    private func card(_ entry: PetLibrary.Entry) -> some View {
        let active = entry.id == petID
        return Button { selected = entry } label: {
            VStack(spacing: 6) {
                PixelImageView(store.thumbnail(entry, .idle), size: CGSize(width: 64, height: 64))
                    .frame(height: 70)
                Text(verbatim: entry.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.plum)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(verbatim: PetNames.style(entry.style))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.plum.opacity(0.55))
                    .lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(active ? Theme.pink.opacity(0.55) : Color.white.opacity(0.7)))
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.rose, lineWidth: 2)
                }
            }
            .overlay(alignment: .topTrailing) {
                if entry.isFavorite {
                    Image(systemName: "heart.fill").font(.caption).foregroundStyle(Theme.rose).padding(9)
                }
            }
            .overlay(alignment: .topLeading) {
                if active {
                    Image(systemName: "sparkles").font(.caption).foregroundStyle(Theme.rose).padding(9)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: entry.name))
        .accessibilityValue(active ? Text("In the island") : Text(verbatim: ""))
    }
}
