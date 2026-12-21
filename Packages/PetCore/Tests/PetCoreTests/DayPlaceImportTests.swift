import Foundation
import Testing
@testable import PetCore

struct DayPlaceImportTests {
    @Test func appleMapsLinks() {
        #expect(MapLink.parse("https://maps.apple.com/?ll=45.4642,9.1900&q=Duomo")
                == .point(latitude: 45.4642, longitude: 9.19, name: "Duomo"))
        #expect(MapLink.parse("https://maps.apple.com/place?coordinate=41.9028,12.4964&name=Casa")
                == .point(latitude: 41.9028, longitude: 12.4964, name: "Casa"))
        #expect(MapLink.parse("https://maps.apple.com/?address=Via%20Roma%201,%20Torino")
                == .search("Via Roma 1, Torino"))
    }

    @Test func googleMapsLinks() {
        // The pin (!3d/!4d) wins over the view (@).
        let pin = "https://www.google.com/maps/place/Duomo+di+Milano/@45.46,9.18,17z/data=!3m1!4b1!4m6!3m5!8m2!3d45.4641!4d9.1919"
        #expect(MapLink.parse(pin) == .point(latitude: 45.4641, longitude: 9.1919, name: "Duomo di Milano"))
        #expect(MapLink.parse("https://www.google.com/maps/@45.07,7.68,15z")
                == .point(latitude: 45.07, longitude: 7.68, name: nil))
        #expect(MapLink.parse("https://maps.google.com/?q=45.1,7.2")
                == .point(latitude: 45.1, longitude: 7.2, name: nil))
        #expect(MapLink.parse("https://www.google.com/maps/search/?api=1&query=Piazza+Castello+Torino")
                == .search("Piazza Castello Torino"))
    }

    @Test func wordsAroundAndShortLinks() {
        #expect(MapLink.parse("Ufficio https://maps.apple.com/?ll=45.0,7.0")
                == .point(latitude: 45, longitude: 7, name: "Ufficio"))
        #expect(MapLink.parse("https://maps.app.goo.gl/abc123") == nil)
        #expect(MapLink.isShort(URL(string: "https://maps.app.goo.gl/abc123")!))
        #expect(MapLink.parse("Via Roma 1") == nil)
        #expect(MapLink.parse("https://example.com/?ll=45,7") == nil)
    }

    private func date(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Rome")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }

    private var rome: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Rome")!
        return c
    }

    @Test func nightIsHomeWeekdayIsWork() {
        // Mon 21 Dec 2026.
        let home = DayPlaceSuggestion.guess(latitude: 45, longitude: 7, arrival: date("2026-12-20 22:00"),
                                            departure: date("2026-12-21 07:30"), places: [], declined: [],
                                            calendar: rome)
        #expect(home?.kind == .home)
        let work = DayPlaceSuggestion.guess(latitude: 45.1, longitude: 7.1, arrival: date("2026-12-21 08:45"),
                                            departure: date("2026-12-21 17:30"), places: [], declined: [],
                                            calendar: rome)
        #expect(work?.kind == .work)
        // Saturday daytime, or short: nothing.
        #expect(DayPlaceSuggestion.guess(latitude: 45.1, longitude: 7.1, arrival: date("2026-12-19 09:00"),
                                         departure: date("2026-12-19 17:00"), places: [], declined: [],
                                         calendar: rome) == nil)
        #expect(DayPlaceSuggestion.guess(latitude: 45, longitude: 7, arrival: date("2026-12-21 01:00"),
                                         departure: date("2026-12-21 04:00"), places: [], declined: [],
                                         calendar: rome) == nil)
    }

    @Test func notForMarkedKindsPlacesOrDeclined() {
        let homePlace = DayPlace(name: "Casa", kind: .home, latitude: 45, longitude: 7)
        let night = (date("2026-12-20 22:00"), date("2026-12-21 07:30"))
        // Home already marked: a night elsewhere is not a second home.
        #expect(DayPlaceSuggestion.guess(latitude: 46, longitude: 8, arrival: night.0, departure: night.1,
                                         places: [homePlace], declined: [], calendar: rome)?.kind != .home)
        // Inside a marked place: nothing.
        let work = DayPlace(name: "Ufficio", kind: .work, latitude: 45.2, longitude: 7.2)
        #expect(DayPlaceSuggestion.guess(latitude: 45, longitude: 7, arrival: night.0, departure: night.1,
                                         places: [work, homePlace], declined: [], calendar: rome) == nil)
        // Turned down near there: not again.
        let no = DayPlaceSuggestion(kind: .home, latitude: 45.0005, longitude: 7.0005)
        #expect(DayPlaceSuggestion.guess(latitude: 45, longitude: 7, arrival: night.0, departure: night.1,
                                         places: [], declined: [no], calendar: rome) == nil)
    }
}
