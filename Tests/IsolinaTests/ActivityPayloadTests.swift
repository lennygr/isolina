import Foundation
import PetCore
import Testing

/// Live Activity data (static + dynamic) must stay under 4 KB, also when the
/// sprite pack travels inside the attributes (channel b).
@Suite("Live Activity payload")
struct ActivityPayloadTests {
    let art = BuiltInPets.artwork(id: "nuvola")!

    func worstCaseAttributes() throws -> PetActivityAttributes {
        let pack = try SpriteCodec.encodeFitting(art)
        return PetActivityAttributes(petID: UUID().uuidString, petName: "Nuvolina Pasticcina della Luna",
                                     petVersion: 999, startedAt: .now, channel: .embedded, art: pack,
                                     showsDiagnostics: true)
    }

    @Test func payloadFitsInFourKilobytes() throws {
        let attributes = try worstCaseAttributes()
        let state = PetActivityAttributes.ContentState(animation: .stretch, mode: .still, epoch: .now)
        let attributesSize = try JSONEncoder().encode(attributes).count
        let stateSize = try JSONEncoder().encode(state).count
        print("attributes \(attributesSize) B + state \(stateSize) B")
        #expect(attributesSize + stateSize <= 4096, "\(attributesSize) + \(stateSize) bytes")
    }

    @Test func attributesRoundTrip() throws {
        let attributes = try worstCaseAttributes()
        let data = try JSONEncoder().encode(attributes)
        let decoded = try JSONDecoder().decode(PetActivityAttributes.self, from: data)
        #expect(decoded.art == attributes.art)
        #expect(decoded.petName == attributes.petName)
    }

    @Test func embeddedChannelDrawsThePack() throws {
        let attributes = try worstCaseAttributes()
        let resolved = PetArtResolver.resolve(attributes)
        #expect(resolved.source == .embedded)
        #expect(resolved.artwork.clip(.idle).frames == art.clip(.idle).frames)
    }

    @Test func builtInPetsNeedNoData() {
        let resolved = PetArtResolver.resolve(petID: "nuvola", channel: .auto, embedded: nil)
        #expect(resolved.source == .builtIn)
        let missing = PetArtResolver.resolve(petID: "unknown", channel: .embedded, embedded: nil)
        #expect(missing.source == .placeholder)
    }
}
