import Foundation

/// Reads the App Group identifiers granted by an `embedded.mobileprovision`.
/// Re-signing tools (Sideloadly, AltStore...) may rename App Groups: the
/// profile tells which ones were really granted.
public enum ProvisioningProfile {
    public static let appGroupsKey = "com.apple.security.application-groups"

    /// The XML property list embedded in the CMS envelope.
    public static func propertyList(from data: Data) -> [String: Any]? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex)
        else { return nil }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        return (try? PropertyListSerialization.propertyList(from: xml, format: nil)) as? [String: Any]
    }

    public static func appGroups(from data: Data) -> [String] {
        guard let plist = propertyList(from: data),
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements[appGroupsKey] as? [String]
        else { return [] }
        return groups.filter { !$0.contains("*") }
    }
}
