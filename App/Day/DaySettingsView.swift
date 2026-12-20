import CoreLocation
import PetCore
import SwiftUI

/// Settings › "The day": switches, "My routine", birthday, permissions.
/// Each permission is asked only when its switch is turned on.
struct DaySettingsView: View {
    private var day: DayController { DayController.shared }

    private func toggle(_ key: WritableKeyPath<DayOptions, Bool>) -> Binding<Bool> {
        Binding(get: { day.options[keyPath: key] }, set: { day.options[keyPath: key] = $0 })
    }

    var body: some View {
        Form {
            Section {
                Toggle("Routine", isOn: toggle(\.routine))
                Toggle("Phone reactions", isOn: toggle(\.reactions))
                Toggle("Weather", isOn: toggle(\.weather))
                Toggle("Festivities", isOn: toggle(\.festivities))
            } footer: {
                Text("Phone reactions: charging it eats, low battery it is tired, Low Power Mode it sleeps with a mask, headphones it dances, CarPlay it drives. Weather: an approximate position goes to Open-Meteo, nothing is kept.")
            }
            Section {
                Toggle("Places", isOn: toggle(\.places))
                    .accessibilityIdentifier("day.places")
                NavigationLink {
                    PlacesView()
                } label: {
                    Text("My places")
                }
                Toggle("Motion", isOn: toggle(\.motion))
                    .disabled(!day.motionAvailable)
                    .accessibilityIdentifier("day.motion")
            } footer: {
                Text("Places: at home, at work, at the gym, at the seaside… the pet does what you do there. It needs Location \"Always\": with \"While using the app\" it works only while Isolina is open. Motion: walking it goes for a stroll, running it runs, by bike it cycles, by car it drives; live with the app open, from the last minutes when iOS wakes the app. Everything stays on the iPhone.")
            }
            Section {
                Toggle("Focus", isOn: .constant(false)).disabled(true)
                Toggle("Workouts", isOn: .constant(false)).disabled(true)
            } header: {
                Text("Coming soon")
            }
            Section {
                NavigationLink {
                    RoutineView()
                } label: {
                    Text("My routine")
                }
                DatePicker(selection: Binding(
                    get: {
                        let b = day.birthday ?? DateComponents(month: 1, day: 1)
                        return Calendar.current.date(from: DateComponents(year: 2000, month: b.month, day: b.day))
                            ?? Date()
                    },
                    set: { day.birthday = Calendar.current.dateComponents([.month, .day], from: $0) }),
                           displayedComponents: .date) {
                    Text("My birthday")
                }
            } footer: {
                Text("On your birthday and on your pet's (the day you made it) it wears a crown.")
            }
            Section {
                LabeledContent("Location") { Text(locationText) }
                LabeledContent("Motion") { Text(day.motionAllowed ? LocalizedStringKey("Allowed or not asked yet") : LocalizedStringKey("Denied")) }
                if let w = day.weather {
                    LabeledContent("Weather") {
                        Text(verbatim: "\(Int(w.temperature.rounded())) °C")
                    }
                }
            } header: {
                Text("Permissions")
            }
            Section {
                Text("With the app closed the pet changes activity by itself at the main times of the day (Live Activities scheduled ahead) and when iOS wakes the app. For exact times, use the Shortcuts app: Automation › Time of Day › \"Set the pet's activity\" or \"Pet on automatic\".")
                    .font(.footnote)
            } header: {
                Text("With the app closed")
            }
        }
        .navigationTitle(Text("The day"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var locationText: LocalizedStringKey {
        switch day.options.places ? day.placesStatus : day.locationStatus {
        case .authorizedAlways: "Always"
        case .authorizedWhenInUse: "While using the app"
        case .denied, .restricted: "Not allowed"
        default: "Not asked yet"
        }
    }
}

/// "My routine": the times learned (or set by hand), editable, and "Start over".
struct RoutineView: View {
    private var day: DayController { DayController.shared }

    private func time(_ weekend: Bool, _ key: WritableKeyPath<DayRoutine.Times, Int>) -> Binding<Date> {
        Binding(
            get: {
                let t = weekend ? day.routine.weekend : day.routine.weekday
                return Calendar.current.date(bySettingHour: t[keyPath: key] / 60, minute: t[keyPath: key] % 60,
                                             second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                var weekday = day.learner.manualWeekday ?? day.routine.weekday
                var weekendT = day.learner.manualWeekend ?? day.routine.weekend
                if weekend {
                    weekendT[keyPath: key] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                    day.setRoutine(weekday: day.learner.manualWeekday, weekend: weekendT)
                } else {
                    weekday[keyPath: key] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                    day.setRoutine(weekday: weekday, weekend: day.learner.manualWeekend)
                }
            })
    }

    var body: some View {
        Form {
            ForEach([false, true], id: \.self) { weekend in
                Section {
                    DatePicker(selection: time(weekend, \.wake), displayedComponents: .hourAndMinute) { Text("Wake-up") }
                    DatePicker(selection: time(weekend, \.lunch), displayedComponents: .hourAndMinute) { Text("Lunch") }
                    DatePicker(selection: time(weekend, \.bed), displayedComponents: .hourAndMinute) { Text("Bedtime") }
                } header: {
                    if weekend { Text("Weekend") } else { Text("Weekdays") }
                } footer: {
                    if (weekend ? day.learner.manualWeekend : day.learner.manualWeekday) != nil {
                        Text("Set by you.")
                    } else {
                        Text("Learned from the last 4 weeks (at first, standard times).")
                    }
                }
            }
            Section {
                Button("Start over", role: .destructive) { day.resetRoutine() }
            } footer: {
                Text("Isolina learns your times on this iPhone: for now from when you put the phone on charge at night and take it off in the morning.")
            }
        }
        .navigationTitle(Text("My routine"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
