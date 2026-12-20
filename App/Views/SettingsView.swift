import PetCore
import PetCoreUI
import SwiftUI
import UIKit

struct SettingsView: View {
    @Binding var showOnboarding: Bool
    @Environment(PetActivityController.self) private var controller
    @AppStorage(AppSettings.Key.mode) private var mode: PetAnimationMode = .timer
    @AppStorage(AppSettings.Key.autoRestart) private var autoRestart = true
    @AppStorage(AppSettings.Key.quietHours) private var quietHours = true
    @AppStorage(AppSettings.Key.wakeNotification) private var wakeNotification = true
    @AppStorage(AppSettings.Key.artChannel) private var artChannel: ArtChannel = .auto
    @AppStorage(AppSettings.Key.diagnostics) private var diagnostics = false
    @AppStorage(AppSettings.Key.walk) private var walk = true
    @AppStorage(AppSettings.Key.sounds) private var sounds = true
    @AppStorage(AppSettings.Key.soundVolume) private var soundVolume = 0.8
    @AppStorage(AppSettings.Key.petNotes) private var petNotes: PetNotificationFrequency = .never
    @AppStorage(AppSettings.Key.notesQuietStart) private var notesQuietStart = QuietHours.night.startHour
    @AppStorage(AppSettings.Key.notesQuietEnd) private var notesQuietEnd = QuietHours.night.endHour
    @AppStorage(AppSettings.Key.voiceAlerts) private var voiceAlerts = false
    @Environment(PetLibraryStore.self) private var store
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id

    private var signature: String {
        "\(mode.rawValue)|\(autoRestart)|\(quietHours)|\(wakeNotification)|\(artChannel.rawValue)|\(diagnostics)|\(voiceAlerts)"
    }

    private var notesSignature: String { "\(petNotes.rawValue)|\(notesQuietStart)|\(notesQuietEnd)|\(voiceAlerts)" }

    private var pet: PetLibrary.Entry { store.entryOrDefault(id: petID) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Animation", selection: $mode) {
                        ForEach(PetAnimators.availableModes, id: \.self) { mode in
                            Text(modeName(mode)).tag(mode)
                        }
                    }
                    Toggle("Wandering pet", isOn: $walk)
                } header: {
                    Text("In the island")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if !PetAnimators.timerAvailable {
                            Text("Animation not available on this iPhone: the pet stays still.")
                                .foregroundStyle(Theme.rose)
                        }
                        Text("Animated: up to two frames per second in the island and on the Lock Screen, using only public APIs. Still: one pose, saves a little battery.")
                        Text("Wandering pet: with the app open, the pet comes out of the Dynamic Island, walks around it and plays next to it. Tap it for a heart.")
                    }
                }

                Section {
                    Toggle("Comes back by itself", isOn: $autoRestart)
                    Toggle("Not at night (22–8)", isOn: $quietHours)
                        .disabled(!autoRestart)
                    Toggle("Tell me when it falls asleep", isOn: $wakeNotification)
                } header: {
                    Text("After 8 hours")
                } footer: {
                    Text("iOS removes Live Activities after 8 hours. Isolina asks iOS to bring the pet back right away, and opening the app gives it 8 more hours.")
                }

                Section {
                    Toggle("Sounds", isOn: $sounds)
                    HStack {
                        Image(systemName: "speaker.fill")
                        Slider(value: $soundVolume, in: 0...1) {
                            Text("Volume")
                        } onEditingChanged: { editing in
                            if !editing { PetSounds.play(.call, for: pet) }
                        }
                        Image(systemName: "speaker.wave.3.fill")
                    }
                    .foregroundStyle(Theme.plum)
                    .disabled(!sounds)
                    Button("Listen to \(pet.name)") { PetSounds.play(.babble, for: pet, text: pet.name) }
                        .disabled(!sounds)
                } header: {
                    Text("Sounds")
                } footer: {
                    Text("Every pet has its own voice, made on the spot from its look. Sounds follow the silent switch and never stop your music.")
                }

                Section {
                    Picker("Notes from your pet", selection: $petNotes) {
                        Text("Never").tag(PetNotificationFrequency.never)
                        Text("1–2 a day").tag(PetNotificationFrequency.fewDaily)
                        Text("Often").tag(PetNotificationFrequency.often)
                    }
                    Picker("Quiet from", selection: $notesQuietStart) {
                        ForEach(0..<24, id: \.self) { Text(hour($0), format: .dateTime.hour()).tag($0) }
                    }
                    .disabled(petNotes == .never)
                    Picker("Quiet until", selection: $notesQuietEnd) {
                        ForEach(0..<24, id: \.self) { Text(hour($0), format: .dateTime.hour()).tag($0) }
                    }
                    .disabled(petNotes == .never)
                    Toggle("Pet's voice in island alerts", isOn: $voiceAlerts)
                } header: {
                    Text("When the app is closed")
                } footer: {
                    Text("Little notes with your pet's sound at random times, never in the quiet hours (iOS keeps at most 64). Island alerts: when the pet comes back you hear its voice instead of the chime; iOS may still play its default sound.")
                }

                Section {
                    Button("Change language") { openSystemSettings() }
                } header: {
                    Text("Language")
                } footer: {
                    Text("Isolina speaks English and Italian: pick the language in the iOS Settings.")
                }

                Section {
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        Text("Fonts and animation")
                    }
                    .accessibilityIdentifier("diagnostics.link")
                    LabeledContent("Live Activities") {
                        if controller.activitiesEnabled { Text("On") } else { Text("Off") }
                    }
                    LabeledContent("App Group") {
                        if let id = controller.appGroupID { Text(verbatim: id) } else { Text("Not available") }
                    }
                    Picker("Pet pixels", selection: $artChannel) {
                        Text("Automatic").tag(ArtChannel.auto)
                        Text("App Group only").tag(ArtChannel.appGroup)
                        Text("Activity data only").tag(ArtChannel.embedded)
                    }
                    Toggle("Show where the pixels come from", isOn: $diagnostics)
                    ForEach(controller.activities) { activity in
                        LabeledContent {
                            Text(verbatim: "\(activity.state)")
                        } label: {
                            Text(verbatim: String(activity.id.prefix(8)))
                                .font(.caption.monospaced())
                        }
                    }
                    Button("End all Live Activities", role: .destructive) {
                        Task { await controller.stop() }
                    }
                } header: {
                    Text("Diagnostics")
                } footer: {
                    Text("Free signing may break the App Group: the pet then travels inside the Live Activity data.")
                }

                Section {
                    LabeledContent("Version") { Text(verbatim: version) }
                    Button("Show the welcome again") { showOnboarding = true }
                } header: {
                    Text("About")
                } footer: {
                    Text("Privacy: Isolina collects no data. Everything stays on this iPhone.\nPixel art and code: Isolina. Mask fonts generated with fontTools.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(CandyBackground())
            .navigationTitle(Text("Settings"))
            .onAppear { controller.refresh() }
            .onChange(of: signature) { _, _ in
                Task { await controller.applySettings() }
            }
            .onChange(of: notesSignature) { _, _ in
                let entry = pet, settings = AppSettings.current
                Task { await PetNotes.reschedule(pet: entry, settings: settings) }
            }
        }
    }

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(short) (\(build))"
    }

    private func modeName(_ mode: PetAnimationMode) -> LocalizedStringKey {
        switch mode {
        case .timer: "Animated"
        case .smooth: "Smooth (experimental)"
        case .still: "Still"
        }
    }

    /// Today at `h` o'clock, for the hour pickers.
    private func hour(_ h: Int) -> Date {
        Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: .now) ?? .now
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}
