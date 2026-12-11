import Foundation
import Testing
@testable import PetCore

@Suite("Provisioning profile")
struct ProvisioningProfileTests {
    @Test func readsAppGroupsFromCMSEnvelope() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>Name</key><string>Isolina</string>
        <key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key>
        <array><string>group.com.leonardo.isolina.ABCDE12345</string><string>group.*</string></array>
        </dict></dict></plist>
        """
        var data = Data([0x30, 0x82, 0x01, 0x02, 0x06, 0x09])
        data.append(Data(xml.utf8))
        data.append(Data([0xA0, 0x82, 0x00]))
        #expect(ProvisioningProfile.appGroups(from: data) == ["group.com.leonardo.isolina.ABCDE12345"])
    }

    @Test func garbageGivesNoGroups() {
        #expect(ProvisioningProfile.appGroups(from: Data("nothing here".utf8)).isEmpty)
    }
}
