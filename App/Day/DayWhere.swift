import CoreLocation
import Foundation
import MapKit
import PetCore

/// "Places": where the person is, among the places marked in "My places"
/// (regions watched by iOS, which wakes the app on arrival and departure),
/// or, elsewhere, the kind of place from the map (beach, shop, restaurant…).
/// Only the current place is kept, never a location history.
@MainActor
final class DayWhere: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private(set) var place: DaySignals.Place?
    private(set) var placeActivity: DayActivity?
    private var places: [DayPlace] = []
    private var running = false
    var onChange: (() -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var status: CLAuthorizationStatus { manager.authorizationStatus }
    var accuracy: CLAccuracyAuthorization { manager.accuracyAuthorization }

    /// Turned on: asks "While using the app" first, then "Always" (as iOS
    /// expects), and watches the places.
    func start(_ places: [DayPlace]) {
        self.places = places
        running = true
        askAlways()
        watch()
    }

    private func askAlways() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        default: break
        }
    }

    func stop() {
        running = false
        manager.monitoredRegions.forEach { manager.stopMonitoring(for: $0) }
        manager.stopMonitoringVisits()
        manager.stopMonitoringSignificantLocationChanges()
        set(nil, nil)
    }

    /// The position once (app open, or woken): which place it is.
    func check() {
        guard running, manager.authorizationStatus == .authorizedAlways
                || manager.authorizationStatus == .authorizedWhenInUse else { return }
        manager.requestLocation()
    }

    private func watch() {
        guard running else { return }
        let status = manager.authorizationStatus
        guard status == .authorizedAlways || status == .authorizedWhenInUse else { return }
        let wanted = Dictionary(uniqueKeysWithValues: places.prefix(20).map { ($0.id.uuidString, $0) })
        for region in manager.monitoredRegions where wanted[region.identifier] == nil {
            manager.stopMonitoring(for: region)
        }
        if status == .authorizedAlways, CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) {
            for p in wanted.values {
                let radius = min(max(p.radius, 100), manager.maximumRegionMonitoringDistance)
                let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude),
                                              radius: radius, identifier: p.id.uuidString)
                region.notifyOnEntry = true
                region.notifyOnExit = true
                manager.startMonitoring(for: region)
            }
            // Visits and significant changes: the kind of place outside "My places".
            manager.startMonitoringVisits()
            if CLLocationManager.significantLocationChangeMonitoringAvailable() {
                manager.startMonitoringSignificantLocationChanges()
            }
        }
        check()
    }

    // MARK: Where

    private func locate(_ coordinate: CLLocationCoordinate2D, accuracy: Double) async {
        if let p = DayPlaces.match(latitude: coordinate.latitude, longitude: coordinate.longitude,
                                   accuracy: accuracy, in: places) {
            set(p.kind, p.kind == .custom ? p.activity : nil)
            return
        }
        set(await Self.mapKind(coordinate), nil)
    }

    /// The nearest point of interest within 60 m, as a kind of place.
    private static func mapKind(_ coordinate: CLLocationCoordinate2D) async -> DaySignals.Place? {
        let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: 60)
        guard let response = try? await MKLocalSearch(request: request).start() else { return nil }
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return response.mapItems
            .compactMap { item -> (DaySignals.Place, Double)? in
                guard let raw = item.pointOfInterestCategory?.rawValue,
                      let kind = DayPlaces.kind(mapCategory: raw) else { return nil }
                return (kind, item.location.distance(from: here))
            }
            .min { $0.1 < $1.1 }?.0
    }

    private func set(_ place: DaySignals.Place?, _ activity: DayActivity?) {
        guard place != self.place || activity != placeActivity else { return }
        self.place = place
        placeActivity = activity
        onChange?()
    }

    private func entered(_ id: String) {
        guard let p = places.first(where: { $0.id.uuidString == id }) else { return }
        set(p.kind, p.kind == .custom ? p.activity : nil)
    }

    private func exited(_ id: String) {
        guard let p = places.first(where: { $0.id.uuidString == id }), place == p.kind else { return }
        set(nil, nil)
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            // Right after "While using the app": the "Always" question.
            if self.running, self.status == .authorizedWhenInUse { self.askAlways() }
            self.watch()
            self.onChange?()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last else { return }
        let c = l.coordinate, accuracy = l.horizontalAccuracy
        Task { @MainActor in await self.locate(c, accuracy: accuracy) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in self.entered(id) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in self.exited(id) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        let c = visit.coordinate, accuracy = visit.horizontalAccuracy
        let arrival = visit.arrivalDate, departure = visit.departureDate
        let left = departure != .distantFuture
        Task { @MainActor in
            if left {
                self.set(nil, nil)
                if arrival != .distantPast, accuracy < 200 {
                    PlaceSuggestions.notice(latitude: c.latitude, longitude: c.longitude, arrival: arrival,
                                            departure: departure, places: self.places)
                }
            } else {
                await self.locate(c, accuracy: accuracy)
            }
        }
    }
}

/// "Is this place Home?": one guess at a time from a long stay, kept only on
/// the phone (its point, and the points turned down).
@MainActor
enum PlaceSuggestions {
    private static let currentKey = "day.placeSuggestion"
    private static let declinedKey = "day.placeDeclined"
    private static var sampleDone = false

    static var current: DayPlaceSuggestion? {
        get {
            if let data = UserDefaults.standard.data(forKey: currentKey),
               let s = try? JSONDecoder().decode(DayPlaceSuggestion.self, from: data) { return s }
            // UI tests: a sample guess (Rome).
            return UserDefaults.standard.bool(forKey: "uiTestPlaceSuggestion") && !sampleDone
                ? DayPlaceSuggestion(kind: .home, latitude: 41.8902, longitude: 12.4922) : nil
        }
        set {
            UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: currentKey)
        }
    }

    static var declined: [DayPlaceSuggestion] {
        guard let data = UserDefaults.standard.data(forKey: declinedKey) else { return [] }
        return (try? JSONDecoder().decode([DayPlaceSuggestion].self, from: data)) ?? []
    }

    static func notice(latitude: Double, longitude: Double, arrival: Date, departure: Date, places: [DayPlace]) {
        guard UserDefaults.standard.data(forKey: currentKey) == nil,
              let guess = DayPlaceSuggestion.guess(latitude: latitude, longitude: longitude, arrival: arrival,
                                                   departure: departure, places: places, declined: declined)
        else { return }
        current = guess
    }

    static func decline() {
        guard let s = current else { return }
        let list = Array((declined + [s]).suffix(10))
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: declinedKey)
        sampleDone = true
        current = nil
    }

    static func accepted() {
        current = nil
        sampleDone = true
    }
}

/// "My places": search an address or a place by name.
enum DayPlaceSearch {
    struct Result: Identifiable, Hashable {
        let id = UUID()
        var name: String
        var latitude: Double
        var longitude: Double
        var kind: DaySignals.Place?
    }

    @MainActor
    static func search(_ query: String, near: CLLocationCoordinate2D?) async -> [Result] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.address, .pointOfInterest]
        if let near {
            request.region = MKCoordinateRegion(center: near, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
        }
        guard let response = try? await MKLocalSearch(request: request).start() else { return [] }
        return response.mapItems.prefix(10).map { item in
            let c = item.location.coordinate
            return Result(name: item.name ?? query, latitude: c.latitude, longitude: c.longitude,
                          kind: item.pointOfInterestCategory.flatMap { DayPlaces.kind(mapCategory: $0.rawValue) })
        }
    }
}
