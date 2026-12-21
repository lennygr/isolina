import CoreLocation
import MapKit
import PetCore
import SwiftUI
import UIKit

/// "My places": home, work, gym, school and places of one's own, found by
/// address or name, each with a radius. Only these points stay on the phone.
struct PlacesView: View {
    private var day: DayController { DayController.shared }
    @State private var adding = false
    /// Permissions change in Settings: read again when the app comes back.
    @State private var tick = 0

    var body: some View {
        Form {
            permissionSection
            if let suggestion {
                PlaceSuggestionSection(suggestion: suggestion) { tick += 1 }
            }
            Section {
                ForEach(day.places) { place in
                    NavigationLink {
                        PlaceEditor(place: place)
                    } label: {
                        Label {
                            VStack(alignment: .leading) {
                                Text(verbatim: place.name)
                                Text(PlaceTexts.name(place.kind)).font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: PlaceTexts.icon(place.kind))
                        }
                    }
                }
                .onDelete { day.places.remove(atOffsets: $0) }
                Button {
                    adding = true
                } label: {
                    Label("Add a place", systemImage: "plus")
                }
                .accessibilityIdentifier("places.add")
            } footer: {
                Text("Arriving at one of these places, the pet changes within a few minutes, also with the app closed. Elsewhere it guesses from the map (beach, shops, restaurants…). Isolina keeps no history of where you have been.")
            }
        }
        .navigationTitle(Text("My places"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding) {
            NavigationStack { PlaceSearchView() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            tick += 1
        }
    }

    private var suggestion: DayPlaceSuggestion? {
        let _ = tick
        return PlaceSuggestions.current
    }

    /// "Always": why, where it stands, and the way to Settings.
    private var permissionSection: some View {
        let _ = tick
        let status = day.placesStatus
        return Section {
            LabeledContent("Location") {
                Text(statusText(status))
                    .foregroundStyle(status == .authorizedAlways ? Color.green : Color.orange)
            }
            .accessibilityIdentifier("places.permission")
            if status == .authorizedAlways || status == .authorizedWhenInUse, day.placesAccuracyReduced {
                Label("Precise Location is off: Isolina may not tell your places apart. Turn it on in Settings.",
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if status != .authorizedAlways {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Label("Open Settings", systemImage: "gear")
                }
                .accessibilityIdentifier("places.openSettings")
            }
        } header: {
            Text("Permission")
        } footer: {
            Text("With \"Always\", iOS wakes Isolina when you arrive at or leave one of your places, also with the app closed. With \"While using the app\", the pet changes only when you open it. In Settings: Isolina › Location › Always, and Precise Location on.")
        }
    }

    private func statusText(_ status: CLAuthorizationStatus) -> LocalizedStringKey {
        switch status {
        case .authorizedAlways: "Always"
        case .authorizedWhenInUse: "While using the app"
        case .denied, .restricted: "Not allowed"
        default: "Not asked yet"
        }
    }
}

/// Search an address or a place, then mark it.
struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [DayPlaceSearch.Result] = []
    @State private var searching = false
    @State private var note: LocalizedStringKey?
    @State private var chosen: DayPlaceSearch.Result?
    /// From the contact card: after saving one, the others stay to save.
    @State private var fromCard = false

    var body: some View {
        List {
            Section {
                TextField("Address, place or Maps link", text: $query)
                    .textContentType(.fullStreetAddress)
                    .submitLabel(.search)
                    .onSubmit { Task { await search(query) } }
                    .accessibilityIdentifier("places.query")
                Button {
                    Task { await fromContactCard() }
                } label: {
                    Label("From my contact card", systemImage: "person.crop.circle")
                }
                .accessibilityIdentifier("places.fromCard")
                PasteButton(payloadType: String.self) { strings in
                    let text = strings.first ?? ""
                    Task { @MainActor in
                        query = text
                        await search(text)
                    }
                }
                .accessibilityIdentifier("places.paste")
            } footer: {
                Text("In Apple Maps or Google Maps: Share › Copy, then Paste here. From your contact card: the Home and Work addresses, without typing.")
            }
            Section {
                if searching { ProgressView() }
                if let note { Text(note).foregroundStyle(.secondary) }
                ForEach(results) { r in
                    Button {
                        chosen = r
                    } label: {
                        Label {
                            Text(verbatim: r.name)
                        } icon: {
                            Image(systemName: PlaceTexts.icon(r.kind ?? .home))
                        }
                    }
                }
            }
        }
        .navigationTitle(Text("Add a place"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $chosen) { r in
            PlaceEditor(place: DayPlace(name: r.name, kind: r.kind ?? .home, latitude: r.latitude,
                                        longitude: r.longitude),
                        isNew: true) { saved(r) }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }

    private func saved(_ r: DayPlaceSearch.Result) {
        results.removeAll { $0.id == r.id }
        if fromCard, !results.isEmpty { chosen = nil } else { dismiss() }
    }

    private func search(_ text: String) async {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searching = true
        note = nil
        fromCard = false
        defer { searching = false }
        if MapLink.firstURL(in: q) != nil {
            switch await MapLinkResolver.resolve(q) {
            case .point(let lat, let lon, let name):
                results = [DayPlaceSearch.Result(name: name ?? String(localized: "Shared place"),
                                                 latitude: lat, longitude: lon, kind: nil)]
            case .search(let words):
                results = await DayPlaceSearch.search(words, near: nil)
            case nil:
                results = []
                note = "This link does not say where the place is. Try the address."
            }
            return
        }
        results = await DayPlaceSearch.search(q, near: nil)
        if results.isEmpty { note = "Nothing found." }
    }

    /// Each address of the card, found on the map, named Home or Work by its label.
    private func fromContactCard() async {
        let addresses = await ContactAddressPicker.pick()
        guard !addresses.isEmpty else { return }
        searching = true
        note = nil
        defer { searching = false }
        var found: [DayPlaceSearch.Result] = []
        for a in addresses {
            guard var r = await DayPlaceSearch.search(a.text, near: nil).first else { continue }
            r.kind = a.kind ?? r.kind
            switch a.kind {
            case .home?: r.name = String(localized: "Home")
            case .work?: r.name = String(localized: "Work")
            default: r.name = a.text
            }
            found.append(r)
        }
        // Home first, then Work.
        results = found.sorted { rank($0.kind) < rank($1.kind) }
        fromCard = true
        if results.isEmpty { note = "The addresses of this card were not found on the map." }
    }

    private func rank(_ kind: DaySignals.Place?) -> Int {
        kind == .home ? 0 : kind == .work ? 1 : 2
    }
}

/// Name, kind, radius and, for a place of one's own, what the pet does there.
struct PlaceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var place: DayPlace
    var isNew = false
    var onSaved: () -> Void = {}
    private var day: DayController { DayController.shared }

    var body: some View {
        Form {
            Section {
                PlaceMap(place: place)
                    .frame(height: 180)
                    .listRowInsets(EdgeInsets())
            }
            Section {
                TextField("Name", text: $place.name)
                Picker("Kind", selection: $place.kind) {
                    ForEach(DaySignals.Place.allCases, id: \.self) { kind in
                        Label(PlaceTexts.name(kind), systemImage: PlaceTexts.icon(kind)).tag(kind)
                    }
                }
                if place.kind == .custom {
                    Picker("The pet", selection: $place.activity) {
                        Text("Follows the routine").tag(DayActivity?.none)
                        ForEach(DayActivity.pickable, id: \.self) { a in
                            Text(verbatim: PetText.caption(a)).tag(DayActivity?.some(a))
                        }
                    }
                }
            }
            Section {
                Slider(value: $place.radius, in: 100...1000, step: 50) {
                    Text("Radius")
                }
                LabeledContent("Radius") { Text(verbatim: "\(Int(place.radius)) m") }
            } footer: {
                Text("A larger radius notices the place sooner but less precisely (iOS works best from 100–200 m).")
            }
        }
        .navigationTitle(Text(verbatim: place.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    var all = day.places
                    if let i = all.firstIndex(where: { $0.id == place.id }) { all[i] = place } else { all.append(place) }
                    day.places = all
                    if isNew { onSaved() } else { dismiss() }
                }
                .accessibilityIdentifier("places.save")
            }
        }
    }
}

enum PlaceTexts {
    static func name(_ p: DaySignals.Place) -> LocalizedStringKey {
        switch p {
        case .home: "Home"
        case .work: "Work"
        case .gym: "Gym"
        case .school: "School"
        case .beach: "Seaside"
        case .shop: "Shops"
        case .nightlife: "Nightlife"
        case .restaurant: "Restaurant"
        case .cafe: "Café"
        case .station: "Station"
        case .airport: "Airport"
        case .park: "Park"
        case .custom: "My own place"
        }
    }

    static func icon(_ p: DaySignals.Place) -> String {
        switch p {
        case .home: "house.fill"
        case .work: "briefcase.fill"
        case .gym: "dumbbell.fill"
        case .school: "graduationcap.fill"
        case .beach: "beach.umbrella.fill"
        case .shop: "bag.fill"
        case .nightlife: "party.popper.fill"
        case .restaurant: "fork.knife"
        case .cafe: "cup.and.saucer.fill"
        case .station: "tram.fill"
        case .airport: "airplane"
        case .park: "tree.fill"
        case .custom: "mappin"
        }
    }
}

/// The place on the map, with its radius: to check it is the right one.
struct PlaceMap: View {
    let place: DayPlace

    private var center: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
    }

    var body: some View {
        Map(initialPosition: .region(MKCoordinateRegion(center: center, latitudinalMeters: 900,
                                                        longitudinalMeters: 900)),
            interactionModes: [.pan, .zoom]) {
            MapCircle(center: center, radius: place.radius)
                .foregroundStyle(Color.accentColor.opacity(0.15))
                .stroke(Color.accentColor, lineWidth: 1)
            Marker(place.name, coordinate: center)
        }
        .accessibilityIdentifier("places.map")
    }
}

/// "Is this place Home?" from a long stay noticed by iOS.
struct PlaceSuggestionSection: View {
    let suggestion: DayPlaceSuggestion
    let onAnswer: () -> Void
    @State private var editing = false

    var body: some View {
        Section {
            PlaceMap(place: place)
                .frame(height: 150)
                .listRowInsets(EdgeInsets())
            HStack {
                Button("Yes") { editing = true }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("places.suggestion.yes")
                Spacer()
                Button("No") {
                    PlaceSuggestions.decline()
                    onAnswer()
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("places.suggestion.no")
            }
            // On the row, not on the Section: a sheet on a List section does not open.
            .sheet(isPresented: $editing) {
                NavigationStack {
                    PlaceEditor(place: place, isNew: true) {
                        PlaceSuggestions.accepted()
                        editing = false
                        onAnswer()
                    }
                }
            }
        } header: {
            Text(suggestion.kind == .work ? "Is this place Work?" : "Is this place Home?")
        } footer: {
            Text(suggestion.kind == .work
                 ? "You spent a weekday here. Only this point stays on the phone."
                 : "You spent the night here. Only this point stays on the phone.")
        }
    }

    private var place: DayPlace {
        DayPlace(name: suggestion.kind == .work ? String(localized: "Work") : String(localized: "Home"), kind: suggestion.kind,
                 latitude: suggestion.latitude, longitude: suggestion.longitude)
    }
}
