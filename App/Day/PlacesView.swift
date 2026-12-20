import CoreLocation
import PetCore
import SwiftUI

/// "My places": home, work, gym, school and places of one's own, found by
/// address or name, each with a radius. Only these points stay on the phone.
struct PlacesView: View {
    private var day: DayController { DayController.shared }
    @State private var adding = false

    var body: some View {
        Form {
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
    }
}

/// Search an address or a place, then mark it.
struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [DayPlaceSearch.Result] = []
    @State private var searching = false

    var body: some View {
        List {
            Section {
                TextField("Address or place", text: $query)
                    .textContentType(.fullStreetAddress)
                    .submitLabel(.search)
                    .onSubmit { Task { await search() } }
                    .accessibilityIdentifier("places.query")
            }
            Section {
                if searching { ProgressView() }
                ForEach(results) { r in
                    NavigationLink {
                        PlaceEditor(place: DayPlace(name: r.name, kind: r.kind ?? .home, latitude: r.latitude,
                                                    longitude: r.longitude),
                                    isNew: true) { dismiss() }
                    } label: {
                        Text(verbatim: r.name)
                    }
                }
            }
        }
        .navigationTitle(Text("Add a place"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true
        results = await DayPlaceSearch.search(q, near: nil)
        searching = false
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
