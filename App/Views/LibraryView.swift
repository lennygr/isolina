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
    @State private var category: LibraryCategory?
    @State private var query = ""
    @State private var selected: PetLibrary.Entry?
    @State private var making: PetLibrary.CustomPet?
    @State private var fromPhoto = false
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground

    private var filtered: [PetLibrary.Entry] {
        store.entries.filter { entry in
            (styleFilter == nil || entry.style == styleFilter)
                && (speciesFilter == nil || entry.species == speciesFilter)
                && (!favoritesOnly || entry.isFavorite)
                && (category == nil || LibraryCategory.of(entry).contains(category!))
                && matches(entry)
        }
    }

    /// Search: the name or the species, without accents or capitals.
    private func matches(_ entry: PetLibrary.Entry) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return entry.name.range(of: q, options: options) != nil
            || PetNames.species(entry.species).range(of: q, options: options) != nil
            || (BuiltInPets.gallerySpeciesName(id: entry.id)?.range(of: q, options: options) != nil)
    }

    /// Without filters: one section per category, in order.
    private var sectioned: Bool {
        category == nil && styleFilter == nil && speciesFilter == nil && !favoritesOnly
            && query.trimmingCharacters(in: .whitespaces).isEmpty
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
                    if sectioned {
                        ForEach(LibraryCategory.allCases, id: \.self) { c in
                            let pets = filtered.filter { LibraryCategory.of($0).first == c }
                            if !pets.isEmpty {
                                Text(verbatim: PetNames.category(c))
                                    .font(.title3.weight(.heavy))
                                    .foregroundStyle(Theme.plum)
                                    .padding(.top, 6)
                                    .accessibilityAddTraits(.isHeader)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 12)], spacing: 12) {
                                    ForEach(pets) { card($0) }
                                }
                            }
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 12)], spacing: 12) {
                            ForEach(filtered) { card($0) }
                        }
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
            .courtyardScrolling()
            .background(CandyBackground())
            .navigationTitle(Text("Library"))
            .searchable(text: $query, prompt: Text("Search pets"))
            .sheet(item: $selected) { entry in
                PetDetailView(entryID: entry.id)
                    .environment(store)
                    .environment(controller)
                    .environment(\.petLivePreview, true)
            }
            .sheet(item: $making) { pet in
                PetMakerView(pet: pet)
                    .hidesCourtyard()
                    .environment(store)
                    .environment(controller)
            }
            .onAppear {
                // UI tests (CI): straight to "Pet from a photo".
                if UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestPhotoPet) && !fromPhoto {
                    fromPhoto = true
                }
            }
            .sheet(isPresented: $fromPhoto) {
                PhotoPetView(mode: UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestPhotoPet)
                             ? .pixelate : .model)
                    .hidesCourtyard()
                    .environment(store)
                    .environment(controller)
            }
        }
    }

    /// Create: two big buttons, from scratch (the Pet Maker) or from a photo.
    private var createSection: some View {
        HStack(spacing: 12) {
            bigButton("Create from scratch", "wand.and.stars", id: "library.create.scratch") {
                making = PetLibrary.CustomPet(recipe: PetMakerView.starterRecipe())
            }
            bigButton("Create from a photo", "camera.macro", id: "library.create.photo") {
                fromPhoto = true
            }
        }
        .padding(.top, 8)
    }

    private func bigButton(_ title: LocalizedStringKey, _ icon: String, id: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Theme.rose)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.plum)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 130)
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.white.opacity(0.75)))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Theme.pink.opacity(0.8), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip(Text("All"), on: styleFilter == nil && speciesFilter == nil && !favoritesOnly && category == nil) {
                        styleFilter = nil
                        speciesFilter = nil
                        favoritesOnly = false
                        category = nil
                    }
                    ForEach(LibraryCategory.allCases, id: \.self) { c in
                        chip(Text(verbatim: PetNames.category(c)), on: category == c) {
                            category = category == c ? nil : c
                        }
                        .accessibilityIdentifier("library.category.\(c.rawValue)")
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
