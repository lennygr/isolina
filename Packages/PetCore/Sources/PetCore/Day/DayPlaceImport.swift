import Foundation

/// A place shared from Apple Maps or Google Maps (a link, maybe with some
/// words around it): the point, or the words to search.
public enum MapLink: Hashable, Sendable {
    case point(latitude: Double, longitude: Double, name: String?)
    case search(String)

    /// The first link in the text.
    public static func firstURL(in text: String) -> URL? {
        urlRange(in: text).flatMap { URL(string: String(text[$0])) }
    }

    static func urlRange(in text: String) -> Range<String.Index>? {
        text.range(of: #"https?://[^\s<>"]+"#, options: .regularExpression)
    }

    /// Short links (maps.app.goo.gl, goo.gl/maps, maps.apple/p) say where only
    /// after following them.
    public static func isShort(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        return host == "maps.app.goo.gl" || host == "goo.gl" || host == "maps.apple" || host == "g.co"
    }

    public static func isMapLink(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        return isShort(url) || host.hasSuffix("maps.apple.com") || host.hasPrefix("maps.google.")
            || (host.contains("google.") && url.path.hasPrefix("/maps"))
    }

    /// What the text shares; nil if it holds no map link.
    public static func parse(_ text: String) -> MapLink? {
        guard let r = urlRange(in: text), let url = URL(string: String(text[r])), isMapLink(url), !isShort(url)
        else { return nil }
        var rest = text
        rest.removeSubrange(r)
        let around = rest.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return parse(url, name: around.isEmpty ? nil : around)
    }

    public static func parse(_ url: URL, name given: String? = nil) -> MapLink? {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ key: String) -> String? {
            items.first { $0.name == key }?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        let path = url.path.removingPercentEncoding ?? url.path
        // Name: Apple's q or name, Google's /place/<name>/.
        var name = given ?? value("name")
        if name == nil, let r = path.range(of: "/place/") {
            let rest = path[r.upperBound...].split(separator: "/").first.map(String.init)
            name = rest?.replacingOccurrences(of: "+", with: " ")
        }
        if name == nil, let q = value("q"), pair(q) == nil { name = q }
        // Google's pin (!3d<lat>!4d<lon>) is the place; @lat,lon is only the view.
        let whole = url.absoluteString
        if let lat = number(after: "!3d", in: whole), let lon = number(after: "!4d", in: whole), valid(lat, lon) {
            return .point(latitude: lat, longitude: lon, name: name)
        }
        for key in ["ll", "coordinate", "q", "query", "center", "sll", "destination", "daddr"] {
            if let v = value(key), let p = pair(v) { return .point(latitude: p.0, longitude: p.1, name: name) }
        }
        if let r = path.range(of: "@"), let p = pair(String(path[r.upperBound...])) {
            return .point(latitude: p.0, longitude: p.1, name: name)
        }
        if let words = value("address") ?? value("q") ?? value("query") ?? value("daddr") ?? name {
            return .search(words.replacingOccurrences(of: "+", with: " "))
        }
        return nil
    }

    /// "45.46,9.19" (also with spaces or more after it, as in "@45.46,9.19,17z").
    static func pair(_ s: String) -> (Double, Double)? {
        guard let r = s.range(of: #"^\s*-?\d{1,3}(\.\d+)?\s*,\s*-?\d{1,3}(\.\d+)?"#, options: .regularExpression)
        else { return nil }
        let parts = s[r].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]), valid(lat, lon) else { return nil }
        return (lat, lon)
    }

    static func number(after marker: String, in s: String) -> Double? {
        guard let r = s.range(of: marker) else { return nil }
        let tail = s[r.upperBound...]
        guard let m = tail.range(of: #"^-?\d+(\.\d+)?"#, options: .regularExpression) else { return nil }
        return Double(tail[m])
    }

    static func valid(_ lat: Double, _ lon: Double) -> Bool {
        abs(lat) <= 90 && abs(lon) <= 180 && !(lat == 0 && lon == 0)
    }
}

/// "Is this place Home?": from one long stay that iOS noticed (a visit),
/// only the guess and its point are kept, never the visits.
public struct DayPlaceSuggestion: Codable, Hashable, Sendable {
    public var kind: DaySignals.Place
    public var latitude: Double
    public var longitude: Double

    public init(kind: DaySignals.Place, latitude: Double, longitude: Double) {
        self.kind = kind
        self.latitude = latitude
        self.longitude = longitude
    }

    /// A night there (it covers 3 am, 4 h or more): Home. A weekday morning to
    /// afternoon (from 6–11, 4 h or more, ending by 21): Work. Nothing for a
    /// kind already marked, a point inside a marked place, or one turned down.
    public static func guess(latitude: Double, longitude: Double, arrival: Date, departure: Date,
                             places: [DayPlace], declined: [DayPlaceSuggestion],
                             calendar: Calendar = .current) -> DayPlaceSuggestion? {
        guard departure > arrival, departure.timeIntervalSince(arrival) >= 4 * 3600 else { return nil }
        if DayPlaces.match(latitude: latitude, longitude: longitude, in: places) != nil { return nil }
        let kinds = Set(places.map(\.kind))
        var kind: DaySignals.Place?
        if !kinds.contains(.home), coversNight(arrival, departure, calendar) {
            kind = .home
        } else if !kinds.contains(.work) {
            let start = calendar.component(.hour, from: arrival)
            let end = calendar.component(.hour, from: departure)
            let sameDay = calendar.isDate(arrival, inSameDayAs: departure)
            if sameDay, !calendar.isDateInWeekend(arrival), (6...11).contains(start), end < 21 { kind = .work }
        }
        guard let kind else { return nil }
        let turnedDown = declined.contains {
            $0.kind == kind && DayPlaces.distance(latitude, longitude, $0.latitude, $0.longitude) < 300
        }
        return turnedDown ? nil : DayPlaceSuggestion(kind: kind, latitude: latitude, longitude: longitude)
    }

    static func coversNight(_ arrival: Date, _ departure: Date, _ calendar: Calendar) -> Bool {
        var day = calendar.startOfDay(for: arrival)
        while day <= departure {
            if let three = calendar.date(bySettingHour: 3, minute: 0, second: 0, of: day),
               three >= arrival, three <= departure { return true }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return false
    }
}
