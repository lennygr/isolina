import Foundation

/// A place marked on the map ("My places"): home, work, gym, school or one
/// of the person's own. Only these points are kept, never a location history.
public struct DayPlace: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: DaySignals.Place
    public var latitude: Double
    public var longitude: Double
    /// Metres.
    public var radius: Double
    /// For a place of the person's own: what the pet does there (nil: the routine).
    public var activity: DayActivity?

    public init(id: UUID = UUID(), name: String, kind: DaySignals.Place, latitude: Double, longitude: Double,
                radius: Double = 150, activity: DayActivity? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.latitude = latitude
        self.longitude = longitude
        self.radius = radius
        self.activity = activity
    }
}

public enum DayPlaces {
    /// Metres between two points (haversine).
    public static func distance(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6_371_000.0, rad = Double.pi / 180
        let dLat = (lat2 - lat1) * rad, dLon = (lon2 - lon1) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * rad) * cos(lat2 * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, a.squareRoot()))
    }

    /// The marked place the point is in (the nearest if several), counting the
    /// position's accuracy (up to 100 m) in the person's favour.
    public static func match(latitude: Double, longitude: Double, accuracy: Double = 0,
                             in places: [DayPlace]) -> DayPlace? {
        places
            .map { ($0, distance(latitude, longitude, $0.latitude, $0.longitude)) }
            .filter { $0.1 <= $0.0.radius + min(max(accuracy, 0), 100) }
            .min { $0.1 < $1.1 }?.0
    }

    /// A MapKit point-of-interest category (`MKPointOfInterestCategory`
    /// raw value, e.g. "MKPOICategoryBeach") as a kind of place.
    public static func kind(mapCategory raw: String) -> DaySignals.Place? {
        let name = raw.replacingOccurrences(of: "MKPOICategory", with: "")
        switch name {
        case "Beach", "Marina": return .beach
        case "Store", "FoodMarket", "Pharmacy": return .shop
        case "Nightlife", "Brewery", "Winery", "MusicVenue": return .nightlife
        case "Restaurant", "Bakery": return .restaurant
        case "Cafe": return .cafe
        case "FitnessCenter", "Stadium": return .gym
        case "PublicTransport": return .station
        case "Airport": return .airport
        case "School", "University", "Library": return .school
        case "Park", "NationalPark", "Campground": return .park
        default: return nil
        }
    }
}

/// One reading of the motion coprocessor (`CMMotionActivity`), without CoreMotion.
public struct DayMotionSample: Hashable, Sendable {
    public var walking = false
    public var running = false
    public var cycling = false
    public var automotive = false
    public var stationary = false
    /// 0 low, 1 medium, 2 high.
    public var confidence = 0

    public init(walking: Bool = false, running: Bool = false, cycling: Bool = false, automotive: Bool = false,
                stationary: Bool = false, confidence: Int = 0) {
        self.walking = walking
        self.running = running
        self.cycling = cycling
        self.automotive = automotive
        self.stationary = stationary
        self.confidence = confidence
    }

    /// The motion for the pet (low confidence and standing still: none).
    public var motion: DaySignals.Motion? {
        guard confidence >= 1 else { return nil }
        if running { return .running }
        if cycling { return .cycling }
        if automotive { return .automotive }
        if walking { return .walking }
        return nil
    }
}
