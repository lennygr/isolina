import Foundation
import PetCore

/// Finds the App Group container shared by the app and the widget. Free
/// re-signing (Sideloadly, AltStore...) may rename or drop App Groups, so the
/// ids granted by the provisioning profile are tried too.
enum AppGroup {
    static let configuredID = "group.com.leonardo.isolina"

    static var candidateIDs: [String] {
        var ids = [configuredID]
        if let alt = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] { ids += alt }
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url) {
            ids += ProvisioningProfile.appGroups(from: data)
        }
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    /// The first usable container. With `writable`, a probe file is written.
    static func container(writable: Bool) -> (id: String, url: URL)? {
        for id in candidateIDs {
            guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) else { continue }
            if writable {
                let probe = url.appendingPathComponent(".isolina-probe")
                guard (try? Data("ok".utf8).write(to: probe, options: .atomic)) != nil else { continue }
            } else if !FileManager.default.fileExists(atPath: url.path) {
                continue
            }
            return (id, url)
        }
        return nil
    }
}

/// Pets stored in the App Group (channel a): one sprite pack per pet.
struct SharedPetStore {
    let root: URL

    init?(writable: Bool) {
        guard let container = AppGroup.container(writable: writable) else { return nil }
        root = container.url.appendingPathComponent("Pets", isDirectory: true)
    }

    func url(petID: String) -> URL {
        let safe = petID.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return root.appendingPathComponent("\(safe.isEmpty ? "pet" : safe).json")
    }

    func save(_ pack: EncodedSpritePack, petID: String) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(pack).write(to: url(petID: petID), options: .atomic)
    }

    func load(petID: String) -> EncodedSpritePack? {
        guard let data = try? Data(contentsOf: url(petID: petID)) else { return nil }
        return try? JSONDecoder().decode(EncodedSpritePack.self, from: data)
    }
}
