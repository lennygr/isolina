import Foundation
import Observation
import PetCore
import UniformTypeIdentifiers

extension UTType {
    /// One pet (`.petpack`), declared in Info.plist.
    static let petPack = UTType(exportedAs: "com.leonardo.isolina.petpack")
    /// "Backup completo" (`.isolinabackup`), declared in Info.plist.
    static let isolinaBackup = UTType(exportedAs: "com.leonardo.isolina.backup")
}

/// Export, backup and import of pets: files made on the phone and shared
/// only where the user sends them (Files, iCloud Drive, AirDrop, Messages).
@MainActor @Observable
final class BackupCenter {
    static let shared = BackupCenter()

    /// A file opened and read, waiting for "Import".
    struct Pending: Identifiable {
        let id = UUID()
        var pets: [PetLibrary.CustomPet]
        var styles: [String: PetRenderStyle]
        var favorites: Set<String>
        /// A full backup (nil for a single pet).
        var backup: IsolinaBackup?
    }

    /// What a full backup carries besides the pets.
    struct Parts: Equatable {
        var settings = true
        var routine = true
        var places = false
        var diary = false
    }

    var pending: Pending?
    var failure: String?

    private enum Key {
        static let lastBackup = "backup.lastAt"
        static let snoozed = "backup.snoozedUntil"
    }

    /// Settings saved in a backup (not diagnostics, not the UI tests).
    static let settingKeys = [
        AppSettings.Key.mode, AppSettings.Key.autoRestart, AppSettings.Key.quietHours,
        AppSettings.Key.wakeNotification, AppSettings.Key.walk, AppSettings.Key.walkMode,
    ]

    // MARK: Files

    private func folder() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("share", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func fileName(_ name: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let clean = name.components(separatedBy: bad).joined().trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? "Pet" : clean
    }

    /// `<name>.petpack` for one created pet.
    func packFile(petID: String) -> URL? {
        let library = PetLibraryStore.shared.library
        guard let pet = library.custom.first(where: { $0.id == petID }),
              let data = try? PetBackupCodec.encode(PetPack(pet: pet, style: library.style(of: pet.id))) else { return nil }
        let url = folder().appendingPathComponent(Self.fileName(pet.recipe.name)).appendingPathExtension("petpack")
        return (try? data.write(to: url, options: .atomic)) == nil ? nil : url
    }

    /// "Isolina backup <date>.isolinabackup" with the parts chosen.
    func backupFile(_ parts: Parts) -> URL? {
        let d = UserDefaults.standard
        var backup = IsolinaBackup(library: PetLibraryStore.shared.library, activePetID: d.string(forKey: AppSettings.Key.petID))
        if parts.settings {
            var values: [String: BackupValue] = [:]
            for key in Self.settingKeys {
                switch d.object(forKey: key) {
                case let v as Bool: values[key] = .bool(v)
                case let v as Int: values[key] = .int(v)
                case let v as Double: values[key] = .double(v)
                case let v as String: values[key] = .string(v)
                default: break
                }
            }
            backup.settings = values
        }
        let day = DayController.shared
        if parts.routine {
            backup.dayOptions = day.options
            backup.routine = day.learner
        }
        if parts.places { backup.places = day.places }
        if parts.diary { backup.diary = day.diary }
        guard let data = try? PetBackupCodec.encode(backup) else { return nil }
        let date = Date.now.formatted(.iso8601.year().month().day())
        let url = folder().appendingPathComponent("Isolina backup \(date)").appendingPathExtension("isolinabackup")
        return (try? data.write(to: url, options: .atomic)) == nil ? nil : url
    }

    /// The share sheet was opened on a backup: the reminder waits a month.
    func backupShared() {
        UserDefaults.standard.set(Date.now, forKey: Key.lastBackup)
    }

    var lastBackup: Date? { UserDefaults.standard.object(forKey: Key.lastBackup) as? Date }

    // MARK: Reminder

    /// Once a month, when there are created pets: "Save a backup of your pets".
    var shouldRemind: Bool {
        let d = UserDefaults.standard
        guard !d.bool(forKey: AppSettings.Key.uiTestAutoStart),
              !PetLibraryStore.shared.library.custom.isEmpty
        else { return false }
        let month: TimeInterval = 30 * 86_400
        if let snoozed = d.object(forKey: Key.snoozed) as? Date, snoozed > .now { return false }
        guard let last = lastBackup else { return true }
        return Date.now.timeIntervalSince(last) > month
    }

    func snooze() {
        UserDefaults.standard.set(Date.now.addingTimeInterval(30 * 86_400), forKey: Key.snoozed)
    }

    // MARK: Import

    /// A file from Files, the share sheet or AirDrop: read and checked, then
    /// shown for "Import". A damaged file is refused, never half read.
    func open(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            failure = String(localized: "This file can't be read.")
            return
        }
        do {
            if url.pathExtension.lowercased() == "isolinabackup" {
                let backup = try PetBackupCodec.decodeBackup(data)
                // Achille and Leo of an old backup are built in: not shown as pets to import.
                pending = Pending(pets: backup.library.custom.filter { !BuiltInPets.houseDogIDs.contains($0.id) },
                                  styles: backup.library.styles,
                                  favorites: backup.library.favorites, backup: backup)
            } else {
                let pack = try PetBackupCodec.decodePack(data)
                pending = Pending(pets: [pack.pet], styles: [pack.pet.id: pack.style], favorites: [], backup: nil)
            }
        } catch PetBackupError.newerVersion {
            failure = String(localized: "This file comes from a newer Isolina: update the app to open it.")
        } catch {
            failure = String(localized: "This file is not an Isolina pet or it is damaged.")
        }
    }

    /// Adds the pets (and, for a backup, the parts chosen).
    func apply(_ pending: Pending, duplicates: PetLibrary.DuplicateChoice, parts: Parts) async {
        let store = PetLibraryStore.shared
        var ids: [String: String] = [:]
        if let backup = pending.backup {
            store.update { ids = $0.restore(backup.library, duplicates: duplicates) }
            let d = UserDefaults.standard
            if parts.settings, let settings = backup.settings {
                for key in Self.settingKeys {
                    switch settings[key] {
                    case .bool(let v): d.set(v, forKey: key)
                    case .int(let v): d.set(v, forKey: key)
                    case .double(let v): d.set(v, forKey: key)
                    case .string(let v): d.set(v, forKey: key)
                    case nil: break
                    }
                }
            }
            DayController.shared.restore(options: parts.routine ? backup.dayOptions : nil,
                                         routine: parts.routine ? backup.routine : nil,
                                         places: parts.places ? backup.places : nil,
                                         diary: parts.diary ? backup.diary : nil)
            if let active = backup.activePetID {
                let id = ids[active] ?? active
                if store.entry(id: id) != nil { d.set(id, forKey: AppSettings.Key.petID) }
            }
            if parts.settings { await PetActivityController.shared.applySettings() }
        } else {
            store.update {
                ids = $0.importPets(pending.pets, styles: pending.styles, favorites: pending.favorites,
                                    duplicates: duplicates)
            }
        }
        let active = UserDefaults.standard.string(forKey: AppSettings.Key.petID)
        if let active, ids.values.contains(active) || pending.backup?.activePetID != nil {
            await PetActivityController.shared.petChanged()
        }
        self.pending = nil
    }
}
