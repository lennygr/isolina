import ImagePlayground
import PetCore
import PetCoreUI
import PhotosUI
import SwiftUI

/// "Create from a photo", in 4 steps, all on this iPhone:
/// 1. the photo (with tips; which subject, when there are several; a warning
///    if the pet is small, blurred or dark);
/// 2. "Creating your pet…": cards (big pet + island) in three styles:
///    look-alike (a Pet Maker recipe with the species, breed, colours and
///    markings), pixel from the photo (the photo itself, chibi), cartoon
///    (Image Playground draws it first, where available); more variants;
/// 3. touch up: the Pet Maker for a recipe, the pixel editor for a drawing
///    (and "Improve the poses" with more photos);
/// 4. the name, suggested from the species, and "Save".
/// The photo is not kept unless asked.
struct PhotoPetView: View {
    enum Mode: CaseIterable, Identifiable, Hashable {
        /// "Model + colours": the species' hand-drawn model in the photo's colours.
        case model, lookAlike, pixelate, cartoon
        var id: Self { self }
    }

    enum Step: Int, CaseIterable {
        case photo, create, touchUp, name
    }

    /// The pet made from the photo, before it has a name.
    struct Made: Equatable {
        var recipe: PetRecipe
        var pixel: PixelPet?
        var model: PhotoModelPet? = nil
    }

    @Environment(PetLibraryStore.self) private var store
    @Environment(PetActivityController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @State private var step: Step = .photo
    @State private var mode: Mode
    @State private var item: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showPlayground = false
    @State private var working = false
    @State private var failure: LocalizedStringKey?
    /// The photo read, while choosing among several subjects.
    @State private var image: CGImage?
    @State private var subjects: [CGImage] = []
    @State private var photo: PhotoPetPipeline.Cutout?
    @State private var cartoon: PhotoPetPipeline.Cutout?
    /// The photo file, in memory only: written only with "Keep the original photo".
    @State private var photoData: Data?
    @State private var species: PetSpecies = .cat
    /// The animal recognised (or found by the person), and Vision's three guesses.
    @State private var animal: PhotoAnimal?
    @State private var guesses: [SpeciesGuess.Guess] = []
    @State private var findingAnimal = false
    @State private var animalQuery = ""
    @State private var cards: [Made] = []
    @State private var card = 0
    @State private var round = 0
    @State private var generation = 0
    @State private var made: Made?
    @State private var name = ""
    @State private var keepPhoto = false
    @State private var makeMine = true
    @State private var animation: PetAnimationKind = .happy
    @State private var epoch = Date()
    @State private var drawings = PhotoPreviewCache()
    @State private var makerPet: PetLibrary.CustomPet?

    init(mode: Mode = .model) {
        _mode = State(initialValue: mode)
    }

    /// "Faithful to the photo" only when the photo passed the quality check.
    private var modes: [Mode] {
        Mode.allCases.filter { option in
            switch option {
            case .cartoon: supportsImagePlayground
            case .pixelate: photo?.issues.isEmpty ?? true
            default: true
            }
        }
    }
    private var cleanName: String {
        let typed = PetLibrary.cleanName(name)
        return typed.isEmpty ? PetLibrary.cleanName(PetNames.species(species)) : typed
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Step \(step.rawValue + 1) of 4")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.plum.opacity(0.6))
                    switch step {
                    case .photo: photoStep
                    case .create: createStep
                    case .touchUp: touchUpStep
                    case .name: nameStep
                    }
                    if let failure {
                        Text(failure)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.rose)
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
            .background(CandyBackground())
            .navigationTitle(Text("Create from a photo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step == .photo {
                        Button("Cancel") { dismiss() }
                    } else {
                        Button("Back") { back() }
                    }
                }
            }
        }
        .environment(\.petLivePreview, true)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task { await load { try await picked.loadTransferable(type: Data.self) } }
        }
        .onChange(of: mode) { _, newMode in
            round = 0
            if newMode == .cartoon && cartoon == nil {
                cards = []
            } else {
                makeCards()
            }
        }
        .onChange(of: species) { if step == .create { makeCards() } }
        .onChange(of: animal) { if step == .create && mode == .model { makeCards() } }
        .task {
            // UI tests (CI): a synthetic cut-out cat instead of a photo.
            guard photo == nil, UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestPhotoPet) else { return }
            photo = PhotoPetPipeline.Cutout(image: PetActivityController.sampleCat(), photo: nil, species: .cat,
                                            eyes: [])
            species = .cat
            guesses = SpeciesGuess.top([(identifier: "kitten", confidence: 0.8), (identifier: "rodent", confidence: 0.12),
                                        (identifier: "rabbit", confidence: 0.08)])
            animal = guesses.first?.animal
            step = .create
            makeCards()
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
        .sheet(item: $makerPet) { pet in
            PetMakerView(pet: pet) { edited in
                if var current = made {
                    current.recipe = edited.recipe
                    made = current
                    if !edited.recipe.name.isEmpty { name = edited.recipe.name }
                    epoch = Date()
                }
            }
            .environment(store)
            .environment(controller)
        }
    }

    // MARK: 1. Photo

    private var photoStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("A photo of your pet")
                .font(.title3.weight(.heavy))
                .foregroundStyle(Theme.plum)
            VStack(alignment: .leading, spacing: 8) {
                tip("pawprint.fill", "All of your pet in the picture")
                tip("sun.max.fill", "Good light, not against the light")
                tip("square.dashed", "A plain background")
                tip("eye.fill", "From the front, at the height of its eyes")
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.7)))
            sources
            if working {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Looking for your pet in the photo…")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum)
            }
            if subjects.count > 1 && photo == nil {
                Text("Who is your pet?")
                    .font(.headline)
                    .foregroundStyle(Theme.plum)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 10)], spacing: 10) {
                    ForEach(subjects.indices, id: \.self) { i in
                        Button { Task { await choose(subject: i) } } label: {
                            Image(decorative: subjects[i], scale: 1)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 90)
                                .frame(maxWidth: .infinity)
                                .padding(6)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white.opacity(0.75)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Subject \(i + 1)"))
                    }
                }
                .disabled(working)
            }
            if let photo, !photo.issues.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(photo.issues, id: \.self) { issue in
                        Label(warning(issue), systemImage: "exclamationmark.triangle.fill")
                    }
                    Text("The pet may come out less like yours: you can try another photo.")
                        .foregroundStyle(Theme.plum.opacity(0.7))
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.plum)
                Button { startCreating() } label: {
                    Text("Continue anyway")
                }
                .buttonStyle(CandyButtonStyle())
                .accessibilityIdentifier("photo.continue")
            }
        }
    }

    private func tip(_ icon: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text) } icon: { Image(systemName: icon).foregroundStyle(Theme.rose) }
            .font(.subheadline)
            .foregroundStyle(Theme.plum)
    }

    private func warning(_ issue: PhotoQuality.Issue) -> LocalizedStringKey {
        switch issue {
        case .small: "Your pet is small in this photo."
        case .blurred: "The photo looks blurred."
        case .dark: "The photo is dark."
        }
    }

    private var sources: some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .compatible) {
                Group {
                    if photo == nil && subjects.isEmpty {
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

    // MARK: 2. Create

    private var createStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Text(working || cards.isEmpty ? LocalizedStringKey("Creating your pet…") : "Which one do you like?")
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.plum)
                if working { ProgressView() }
            }
            stylePicker
            if mode == .cartoon && cartoon == nil {
                Button { showPlayground = true } label: {
                    Label("Create cartoon version", systemImage: "paintbrush.pointed.fill")
                }
                .buttonStyle(CandyButtonStyle())
                .disabled(working || photo?.photo == nil)
            }
            if !cards.isEmpty {
                TabView(selection: $card) {
                    ForEach(cards.indices, id: \.self) { i in
                        cardView(cards[i]).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                .frame(height: 250)
                animationPills
                HStack(spacing: 10) {
                    Button {
                        round += 1
                        makeCards()
                    } label: {
                        Label("More variants", systemImage: "arrow.triangle.2.circlepath")
                            .font(.headline)
                            .foregroundStyle(Theme.rose)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .accessibilityIdentifier("photo.variants")
                    Button {
                        made = cards[min(card, cards.count - 1)]
                        step = .touchUp
                    } label: {
                        Label("This one!", systemImage: "heart.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CandyButtonStyle())
                    .accessibilityIdentifier("photo.choose")
                }
                .disabled(working)
            }
            speciesPicker
        }
    }

    private func cardView(_ made: Made) -> some View {
        let drawn = drawings.clip(made, animation)
        let model = PetIslandModel(artwork: drawn.art, animation: animation, name: cleanName,
                                   caption: PetText.caption(animation), togetherLabel: PetText.together,
                                   mode: .timer, epoch: epoch, startedAt: epoch, images: (drawn.body, drawn.face))
        return VStack(spacing: 12) {
            PetStageView(frames: drawn.body, pixels: drawn.art.frameSize, pointsPerPixel: 4.5, epoch: epoch,
                         framesPerSecond: drawn.fps > 1 ? Double(drawn.fps) : 2)
                .id("\(epoch.timeIntervalSince1970)")
                .frame(width: 150, height: 150)
            IslandMock(.compact, model: model)
                .scaleEffect(0.8)
                .frame(width: 200, height: 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(0.7)))
        .padding(.horizontal, 4)
        .padding(.bottom, 24)
    }

    private var stylePicker: some View {
        HStack(spacing: 6) {
            ForEach(modes) { option in
                Button { mode = option } label: {
                    VStack(spacing: 4) {
                        Image(systemName: icon(option)).font(.title3)
                        Text(title(option))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(option == mode ? Color.white : Theme.plum)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(option == mode ? Theme.rose : Color.white.opacity(0.7)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == mode ? .isSelected : [])
                .accessibilityIdentifier("photo.mode.\(option)")
            }
        }
        .disabled(working)
        .sensoryFeedback(.selection, trigger: mode)
    }

    private var animationPills: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(PetAnimationKind.allCases, id: \.self) { kind in
                    pill(Text(verbatim: PetText.animationName(kind)), on: kind == animation) {
                        animation = kind
                        epoch = Date()
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var speciesPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Species")
                .font(.headline)
                .foregroundStyle(Theme.plum)
            if guesses.isEmpty && animal == nil {
                Text("Isolina did not recognise the animal: find it here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(guesses, id: \.animal) { g in
                        pill(Text(verbatim: "\(PetNames.animal(g.animal)) \(g.percent)%"), on: g.animal == animal) {
                            pick(g.animal)
                        }
                        .accessibilityIdentifier("photo.species.\(g.animal.rawValue)")
                    }
                    if let animal, !guesses.contains(where: { $0.animal == animal }) {
                        pill(Text(verbatim: PetNames.animal(animal)), on: true) {}
                    }
                    pill(Text("None of these"), on: findingAnimal) { findingAnimal.toggle() }
                        .accessibilityIdentifier("photo.species.none")
                }
            }
            .scrollIndicators(.hidden)
            if findingAnimal {
                TextField("Search an animal", text: $animalQuery)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("photo.species.search")
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(foundAnimals, id: \.self) { option in
                            pill(Text(verbatim: PetNames.animal(option)), on: option == animal) { pick(option) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var foundAnimals: [PhotoAnimal] {
        let q = animalQuery.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return PhotoAnimal.allCases }
        return PhotoAnimal.allCases.filter {
            PetNames.animal($0).range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    private func pick(_ option: PhotoAnimal) {
        animal = option
        species = option.species
        findingAnimal = false
        animalQuery = ""
    }

    // MARK: 3. Touch up

    private var touchUpStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Touch up")
                .font(.title3.weight(.heavy))
                .foregroundStyle(Theme.plum)
            if let current = made {
                if current.model != nil {
                    cardView(current)
                    animationPills
                    modelEditor
                } else if current.pixel != nil {
                    PixelEditorView(pet: Binding(get: { made?.pixel ?? current.pixel! },
                                                 set: { made?.pixel = $0 }))
                } else {
                    cardView(current)
                    animationPills
                    Button {
                        var recipe = current.recipe
                        recipe.name = cleanName
                        makerPet = PetLibrary.CustomPet(recipe: recipe)
                    } label: {
                        Label("Open in the Pet Maker", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(CandyButtonStyle())
                }
            }
            Button { step = .name } label: {
                Text("Next")
            }
            .buttonStyle(CandyButtonStyle())
            .accessibilityIdentifier("photo.next")
        }
    }

    /// Colours by zone and where the spots are, seen on the poses above.
    private var modelEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            colour("Fur", \.fur)
            colour("Belly", \.belly)
            colour("Ears and beak", \.accent)
            colour("Spots colour", \.patch)
            colour("Eyes", \.eyes)
            Text("Where the spots are")
                .font(.headline)
                .foregroundStyle(Theme.plum)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(PhotoModelPet.Spots.allCases, id: \.self) { option in
                        pill(Text(spotsName(option)), on: made?.model?.spots == option) {
                            made?.model?.spots = option
                        }
                        .accessibilityIdentifier("photo.spots.\(option.rawValue)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.7)))
    }

    private func colour(_ title: LocalizedStringKey, _ key: WritableKeyPath<PhotoModelPet, UInt32>) -> some View {
        ColorPicker(selection: Binding<CGColor>(
            get: { Self.cgColor(made?.model?[keyPath: key] ?? 0x888888) },
            set: { new in if let hex = Self.hex(new) { made?.model?[keyPath: key] = hex } }
        ), supportsOpacity: false) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum)
        }
    }

    private func spotsName(_ spots: PhotoModelPet.Spots) -> LocalizedStringKey {
        switch spots {
        case .none: "No spots"
        case .head: "On the head"
        case .body: "On the body"
        case .both: "Head and body"
        case .stripes: "Stripes"
        }
    }

    static func cgColor(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static func hex(_ color: CGColor) -> UInt32? {
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let c = color.converted(to: srgb, intent: .defaultIntent, options: nil)?.components, c.count >= 3
        else { return nil }
        func byte(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return byte(c[0]) << 16 | byte(c[1]) << 8 | byte(c[2])
    }

    // MARK: 4. Name

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let made { cardView(made) }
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
            Toggle(isOn: $makeMine) { Text("Make it my pet") }
                .font(.subheadline.weight(.semibold))
                .tint(Theme.rose)
            if photoData != nil {
                Toggle(isOn: $keepPhoto) { Text("Keep the original photo") }
                    .font(.subheadline.weight(.semibold))
                    .tint(Theme.rose)
            }
            Button { save() } label: {
                Label("Save", systemImage: "sparkles")
            }
            .buttonStyle(CandyButtonStyle())
            .disabled(made == nil)
            .accessibilityIdentifier("photo.save")
        }
    }

    // MARK: Pieces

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
        case .model: "Model + colours"
        case .lookAlike: "Look-alike"
        case .pixelate: "Faithful to the photo"
        case .cartoon: "Cartoon"
        }
    }

    private func icon(_ mode: Mode) -> String {
        switch mode {
        case .model: "pawprint.fill"
        case .lookAlike: "heart.text.square.fill"
        case .pixelate: "square.grid.3x3.fill"
        case .cartoon: "paintbrush.pointed.fill"
        }
    }

    // MARK: Work

    private func back() {
        failure = nil
        switch step {
        case .photo: dismiss()
        case .create: step = .photo
        case .touchUp: step = .create
        case .name: step = .touchUp
        }
    }

    private func load(_ read: @escaping () async throws -> Data?) async {
        working = true
        failure = nil
        photo = nil
        cartoon = nil
        subjects = []
        defer { working = false }
        guard let data = try? await read(), let picture = PhotoPetPipeline.photo(from: data) else {
            failure = "This photo cannot be read."
            return
        }
        photoData = data
        image = picture
        subjects = await PhotoPetPipeline.subjects(picture)
        if subjects.count <= 1 { await cut(subject: nil) }
    }

    private func choose(subject: Int) async {
        working = true
        defer { working = false }
        await cut(subject: subject)
    }

    /// Cuts the pet out; without warnings, straight on to creating it.
    private func cut(subject: Int?) async {
        guard let image else { return }
        do {
            let cut = try await PhotoPetPipeline.cutout(image, subject: subject)
            photo = cut
            guesses = cut.guesses
            animal = nil
            findingAnimal = cut.guesses.isEmpty
            if let top = cut.guesses.first {
                animal = top.animal
                species = top.animal.species
            } else if let found = cut.species {
                species = found
            } else if let breed = BreedLook.best(cut.labels) {
                species = breed.parts.species
            } else {
                // Not recognised: never a cat by default; a neutral pet until one is chosen.
                species = .mochi
            }
            if cut.issues.isEmpty { startCreating() }
        } catch {
            failure = "No pet found in this photo: try one where it is well in view."
        }
    }

    private func startCreating() {
        round = 0
        step = .create
        if mode == .cartoon && cartoon == nil { mode = .model }
        if mode == .pixelate && !(photo?.issues.isEmpty ?? true) { mode = .model }
        makeCards()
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
        makeCards()
    }

    /// The cards of the current photo, style, species and round of variants.
    private func makeCards() {
        generation += 1
        let mine = generation
        card = 0
        epoch = Date()
        failure = nil
        let source = mode == .cartoon ? cartoon : photo
        guard let source, let look = PhotoLook.analyze(source.image) else {
            cards = []
            return
        }
        var base = PhotoLook.recipe(species: species, analysis: look, name: "")
        let breed = BreedLook.best(source.labels)
        if let breed { base = BreedLook.apply(breed.parts, to: base) }
        if mode == .lookAlike {
            cards = (0..<3).map { Made(recipe: Self.variant(base, round * 3 + $0, breed: breed != nil), pixel: nil) }
            return
        }
        if mode == .model {
            let pet = PhotoModels.pet(animal: animal ?? Self.animal(for: species), analysis: look, breed: breed?.parts)
            cards = (0..<3).map { Made(recipe: base, pixel: nil, model: Self.variant(pet, round * 3 + $0)) }
            return
        }
        working = true
        let image = source.image, pose = source.pose, kind = species
        let options = PixelizeOptions.variants(round: round)
        Task {
            let pets = await Task.detached(priority: .userInitiated) {
                options.compactMap { ChibiPixelizer.pixelate(image, species: kind, pose: pose, options: $0) }
            }.value
            guard mine == generation else { return }
            working = false
            cards = pets.map { Made(recipe: base, pixel: $0) }
            if cards.isEmpty { failure = "This photo cannot be pixelated: try the look-alike." }
        }
    }

    /// The animal for a species picked without a guess.
    static func animal(for species: PetSpecies) -> PhotoAnimal {
        switch species {
        case .cat: .cat
        case .dog: .mediumDog
        case .bunny: .rabbit
        case .hamster: .hamster
        case .penguin: .penguin
        case .bear, .redPanda: .bear
        case .frog: .frog
        default: .smallBird
        }
    }

    /// Model variants: the photo's look first, then other places for the spots
    /// and a lighter or darker belly.
    static func variant(_ pet: PhotoModelPet, _ k: Int) -> PhotoModelPet {
        guard k > 0 else { return pet }
        var v = pet
        let spots = PhotoModelPet.Spots.allCases
        v.spots = spots[((spots.firstIndex(of: pet.spots) ?? 0) + k) % spots.count]
        if k % 2 == 0 { v.belly = PhotoModels.mix(pet.fur, 0xFFFFFF, k % 4 == 0 ? 0.35 : 0.8) }
        return v
    }

    /// Look-alike variants: other eyes, cheeks and mouths (the breed's face stays).
    static func variant(_ r: PetRecipe, _ k: Int, breed: Bool) -> PetRecipe {
        guard k > 0 else { return r }
        var v = r
        let eyes: [PetEyes] = [.sparkle, .big, .dot, .oval]
        v.eyes = eyes[((eyes.firstIndex(of: r.eyes) ?? 0) + k) % eyes.count]
        if r.cheeks != .jowls {
            let cheeks: [PetCheeks] = [.blush, .round, .heart, .none]
            v.cheeks = cheeks[((cheeks.firstIndex(of: r.cheeks) ?? 0) + k / 2) % cheeks.count]
        }
        if !breed {
            let mouths: [PetMouth] = [.cat, .smile, .tiny, .wide]
            v.mouth = mouths[((mouths.firstIndex(of: r.mouth) ?? 0) + k / 3) % mouths.count]
        }
        return v
    }

    private func save() {
        guard let made else { return }
        var recipe = made.recipe
        recipe.name = cleanName
        let pet = PetLibrary.CustomPet(recipe: recipe, pixel: made.model == nil ? made.pixel : nil, model: made.model)
        store.update { $0.save(pet) }
        if keepPhoto, let photoData { PhotoPetPipeline.keep(photoData, for: pet.id) }
        if makeMine {
            petID = pet.id
            Task { await controller.petChanged() }
        }
        dismiss()
    }
}

/// The cards' frames, drawn once per pet and animation.
@MainActor
final class PhotoPreviewCache {
    private var drawn: [Key: Drawn] = [:]

    struct Drawn {
        var art: PetArtwork
        var body: [CGImage]
        var face: [CGImage]
        var fps: Int
    }

    private struct Key: Hashable {
        var recipe: PetRecipe
        var pixel: PixelPet?
        var model: PhotoModelPet?
        var kind: PetAnimationKind
    }

    func clip(_ made: PhotoPetView.Made, _ kind: PetAnimationKind) -> Drawn {
        let key = Key(recipe: made.recipe, pixel: made.pixel, model: made.model, kind: kind)
        if let hit = drawn[key] { return hit }
        let art = made.model.flatMap { PhotoModels.artwork($0, kinds: [kind]) }
            ?? made.pixel.flatMap { $0.sprite == nil ? nil : PixelPetRig.artwork($0) }
            ?? PetRig.artwork(made.recipe, kinds: [kind])
        let clip = art.clip(kind)
        let images = SpriteImage.clipImages(clip.frames, face: clip.face, palette: art.palette, style: .pixelKawaii,
                                            roles: art.roles)
        let value = Drawn(art: art, body: images.body, face: images.face, fps: clip.fps)
        if drawn.count > 24 { drawn.removeAll() }
        drawn[key] = value
        return value
    }
}
