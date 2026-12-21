import Contacts
import ContactsUI
import Foundation
import PetCore
import UIKit

/// "From my contact card": the addresses of one contact (one's own card),
/// picked with the system picker. No Contacts permission: iOS hands over only
/// the contact chosen, and Isolina keeps only the places saved.
@MainActor
final class ContactAddressPicker: NSObject, CNContactPickerDelegate {
    struct Address: Hashable {
        var kind: DaySignals.Place?
        var text: String
    }

    private static var current: ContactAddressPicker?
    private var continuation: CheckedContinuation<[Address], Never>?

    static func pick() async -> [Address] {
        guard let top = topController() else { return [] }
        let picker = CNContactPickerViewController()
        picker.displayedPropertyKeys = [CNContactPostalAddressesKey]
        picker.predicateForEnablingContact = NSPredicate(format: "postalAddresses.@count > 0")
        let helper = ContactAddressPicker()
        picker.delegate = helper
        current = helper
        return await withCheckedContinuation { c in
            helper.continuation = c
            top.present(picker, animated: true)
        }
    }

    private static func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    private func finish(_ addresses: [Address]) {
        continuation?.resume(returning: addresses)
        continuation = nil
        Self.current = nil
    }

    nonisolated func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        MainActor.assumeIsolated { finish([]) }
    }

    nonisolated func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
        let addresses: [Address] = contact.isKeyAvailable(CNContactPostalAddressesKey)
            ? contact.postalAddresses.map { labeled in
                let text = CNPostalAddressFormatter.string(from: labeled.value, style: .mailingAddress)
                    .split(whereSeparator: \.isNewline).joined(separator: ", ")
                let kind: DaySignals.Place? = labeled.label == CNLabelHome ? .home
                    : labeled.label == CNLabelWork ? .work : nil
                return Address(kind: kind, text: text)
            }
            : []
        MainActor.assumeIsolated { finish(addresses) }
    }
}

/// A place shared from Apple Maps or Google Maps (pasted, or from the share
/// sheet): short links are followed once to read where they point.
enum MapLinkResolver {
    static func resolve(_ text: String) async -> MapLink? {
        if let link = MapLink.parse(text) { return link }
        guard let url = MapLink.firstURL(in: text), MapLink.isShort(url) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 10
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let final = response.url, final != url else { return nil }
        var rest = text
        if let r = rest.range(of: url.absoluteString) { rest.removeSubrange(r) }
        rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        return MapLink.parse(final, name: rest.isEmpty ? nil : rest)
    }
}
