import Foundation

/// What the phone and its sensors say right now. Everything stays on the phone.
public struct DaySignals: Hashable, Sendable, Codable {
    public enum Workout: String, Codable, CaseIterable, Hashable, Sendable { case running, cycling, swimming, yoga, other }
    public enum Focus: String, Codable, CaseIterable, Hashable, Sendable {
        case sleep, work, fitness, driving, reading, personal
    }
    public enum Motion: String, Codable, CaseIterable, Hashable, Sendable { case walking, running, cycling, automotive }
    public enum Place: String, Codable, CaseIterable, Hashable, Sendable {
        case home, work, gym, school, beach, shop, nightlife, restaurant, cafe, station, airport, park, custom
    }

    public var charging = false
    public var batteryLow = false
    public var powerSaving = false
    public var headphones = false
    /// Another app is playing music (`AVAudioSession.isOtherAudioPlaying`).
    public var music = false
    public var carPlay = false
    public var workout: Workout?
    public var focus: Focus?
    public var motion: Motion?
    public var place: Place?
    /// In a place of the person's own: what the pet does there.
    public var placeActivity: DayActivity?

    public init(charging: Bool = false, batteryLow: Bool = false, powerSaving: Bool = false, headphones: Bool = false,
                carPlay: Bool = false, workout: Workout? = nil, focus: Focus? = nil, motion: Motion? = nil,
                place: Place? = nil, music: Bool = false) {
        self.music = music
        self.charging = charging
        self.batteryLow = batteryLow
        self.powerSaving = powerSaving
        self.headphones = headphones
        self.carPlay = carPlay
        self.workout = workout
        self.focus = focus
        self.motion = motion
        self.place = place
    }
}

/// The weather for the worn things (Open-Meteo: WMO code, °C, day or night).
public struct DayWeather: Hashable, Sendable, Codable {
    public var code: Int
    public var temperature: Double
    public var isDay: Bool
    public var uvIndex: Double

    public init(code: Int, temperature: Double, isDay: Bool = true, uvIndex: Double = 0) {
        self.code = code
        self.temperature = temperature
        self.isDay = isDay
        self.uvIndex = uvIndex
    }

    public var isRain: Bool { (51...67).contains(code) || (80...82).contains(code) || (95...99).contains(code) }
    public var isSnow: Bool { (71...77).contains(code) || (85...86).contains(code) }
    public var isStrongSun: Bool { isDay && code <= 1 && (uvIndex >= 6 || temperature >= 26) }
}

/// The switches of Settings › "The day".
public struct DayOptions: Hashable, Sendable, Codable {
    public var routine = true
    public var places = false
    public var motion = false
    public var focus = false
    public var workouts = false
    public var weather = false
    public var festivities = true
    public var reactions = true
    /// Focus → activity ("Sleep → sleeps", editable).
    public var focusMap: [DaySignals.Focus: DayActivity] = DayOptions.defaultFocusMap

    public static let defaultFocusMap: [DaySignals.Focus: DayActivity] = [
        .sleep: .sleeping, .work: .working, .fitness: .workout, .driving: .driving, .reading: .reading,
        .personal: .relaxing,
    ]

    public init() {}
}
