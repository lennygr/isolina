import PetCore
import PetCoreUI
import SwiftUI

/// Settings › "Backup": a full backup to share, with optional parts, and import from Files.
struct BackupView: View {
    @State private var parts = BackupCenter.Parts()
    @State private var file: URL?
    @State private var importing = false
    private let center = BackupCenter.shared

    var body: some View {
        Form {
            Section {
                Toggle("Settings", isOn: $parts.settings)
                Toggle("Learned routine", isOn: $parts.routine)
                Toggle("My places", isOn: $parts.places)
                    .accessibilityIdentifier("backup.places")
                Toggle("Diary", isOn: $parts.diary)
            } header: {
                Text("Full backup")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Always included: every pet you made, favourites, styles and the active pet.")
                    if parts.places {
                        Text("Privacy: \"My places\" holds the addresses you marked (home, work…). Keep the file in a safe place and share it only with yourself.")
                            .foregroundStyle(Theme.rose)
                    }
                    if let last = center.lastBackup {
                        Text("Last backup: \(last.formatted(date: .abbreviated, time: .omitted))")
                    }
                }
            }
            Section {
                if let file {
                    ShareLink(item: file) {
                        Label("Save a backup", systemImage: "square.and.arrow.up")
                    }
                    .simultaneousGesture(TapGesture().onEnded { center.backupShared() })
                    .accessibilityIdentifier("backup.share")
                }
                Button {
                    importing = true
                } label: {
                    Label("Import from Files", systemImage: "square.and.arrow.down")
                }
                .accessibilityIdentifier("backup.import")
            } footer: {
                Text("The file stays where you put it: Files, iCloud Drive, AirDrop or Messages. Isolina sends nothing anywhere.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(CandyBackground())
        .navigationTitle(Text("Backup"))
        .task(id: parts) { file = center.backupFile(parts) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.petPack, .isolinaBackup]) { result in
            if case .success(let url) = result { center.open(url) }
        }
    }
}

/// Home: once a month, "Save a backup of your pets" with a direct button.
struct BackupReminderCard: View {
    @State private var showing = false
    @State private var hidden = false

    var body: some View {
        if !hidden, BackupCenter.shared.shouldRemind {
            VStack(alignment: .leading, spacing: 10) {
                Label("Save a backup of your pets", systemImage: "externaldrive.fill.badge.checkmark")
                    .font(.headline)
                Text("Your pets live only on this iPhone: a backup brings them back after a reinstall or on a new phone.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Save a backup") { showing = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("backup.remind")
                    Button("Later") {
                        BackupCenter.shared.snooze()
                        hidden = true
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 22))
            .sheet(isPresented: $showing) {
                NavigationStack {
                    BackupView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { showing = false }
                            }
                        }
                }
            }
        }
    }
}

/// A file opened: what is in it, then "Import".
struct ImportPreviewView: View {
    let pending: BackupCenter.Pending
    @Environment(PetLibraryStore.self) private var store
    @State private var duplicates: PetLibrary.DuplicateChoice = .replace
    @State private var parts = BackupCenter.Parts(settings: true, routine: true, places: true, diary: true)
    @State private var working = false

    private var existing: [PetLibrary.CustomPet] { store.library.duplicates(of: pending.pets) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(pending.pets) { pet in
                        HStack(spacing: 12) {
                            thumbnail(pet)
                                .frame(width: 44, height: 44)
                            Text(verbatim: pet.recipe.name)
                                .font(.headline)
                            Spacer()
                            if existing.contains(where: { $0.id == pet.id }) {
                                Text("Already here")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text(pending.backup == nil ? "Pet" : "Pets")
                }
                if !existing.isEmpty {
                    Section {
                        Picker("Already in the library", selection: $duplicates) {
                            Text("Replace").tag(PetLibrary.DuplicateChoice.replace)
                            Text("Keep both").tag(PetLibrary.DuplicateChoice.keepBoth)
                        }
                        .accessibilityIdentifier("import.duplicates")
                    }
                }
                if let backup = pending.backup {
                    Section {
                        if backup.settings != nil { Toggle("Settings", isOn: $parts.settings) }
                        if backup.routine != nil { Toggle("Learned routine", isOn: $parts.routine) }
                        if backup.places != nil { Toggle("My places", isOn: $parts.places) }
                        if backup.diary != nil { Toggle("Diary", isOn: $parts.diary) }
                    } header: {
                        Text("Also restore")
                    } footer: {
                        Text("Backup of \(backup.created.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(CandyBackground())
            .navigationTitle(Text("Import"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { BackupCenter.shared.pending = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        working = true
                        Task { await BackupCenter.shared.apply(pending, duplicates: duplicates, parts: parts) }
                    }
                    .disabled(working)
                    .accessibilityIdentifier("import.confirm")
                }
            }
        }
    }

    private func entry(_ pet: PetLibrary.CustomPet) -> PetLibrary.Entry? {
        var library = PetLibrary()
        library.importPets([pet], styles: pending.styles, duplicates: .replace)
        return library.entry(id: pet.id)
    }

    @ViewBuilder
    private func thumbnail(_ pet: PetLibrary.CustomPet) -> some View {
        if let entry = entry(pet), let image = store.thumbnail(entry, .idle) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "pawprint.fill")
        }
    }
}

extension View {
    /// Files opened with Isolina (Files, share sheet, AirDrop): the import preview.
    func petImports() -> some View {
        modifier(PetImports())
    }
}

private struct PetImports: ViewModifier {
    @Bindable private var center = BackupCenter.shared

    func body(content: Content) -> some View {
        content
            .onOpenURL { url in
                if url.isFileURL { center.open(url) }
            }
            .sheet(item: $center.pending) { pending in
                ImportPreviewView(pending: pending)
            }
            .alert(Text("Can't import"), isPresented: Binding(get: { center.failure != nil },
                                                             set: { if !$0 { center.failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(verbatim: center.failure ?? "")
            }
    }
}
