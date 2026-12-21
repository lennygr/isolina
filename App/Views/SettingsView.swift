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
    @AppStorage(AppSettings.Key.walkMode) private var walkMode = WalkMode.app.rawValue

    private var signature: String {
        "\(mode.rawValue)|\(autoRestart)|\(quietHours)|\(wakeNotification)|\(artChannel.rawValue)|\(diagnostics)"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Animation", selection: $mode) {
                        ForEach(PetAnimators.availableModes, id: \.self) { mode in
                            Text(modeName(mode)).tag(mode)
                        }
                    }
                    Picker("Wandering pet", selection: Binding(
                        get: { WalkMode.current(walk: walk, mode: walkMode) },
                        set: { mode in
                            walk = mode != .off
                            if mode != .off { walkMode = mode.rawValue }
                        })) {
                        Text("Switched off").tag(WalkMode.off)
                        Text("Around the island").tag(WalkMode.island)
                        Text("In all the app").tag(WalkMode.app)
                    }
                    .accessibilityIdentifier("settings.walkMode")
                } header: {
                    Text("In the island")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if !PetAnimators.timerAvailable {
                            Text("Animation not available on this iPhone: the pet stays still.")
                                .foregroundStyle(Theme.rose)
                        }
                        Text("Animated: up to two frames per second in the island and on the Lock Screen, using only public APIs. Still: one pose, saves a little battery.")
                        Text("Wandering pet: with the app open, the pet comes out of the Dynamic Island and walks around it; in all the app it now and then comes down and strolls along the edges of the screens, doing the day's activity. It never blocks a tap: cuddles are on the big pet and in the island.")
                    }
                }

                Section {
                    NavigationLink {
                        DaySettingsView()
                    } label: {
                        Label("The day", systemImage: "sun.horizon.fill")
                    }
                    .accessibilityIdentifier("day.settings")
                } footer: {
                    Text("Your pet does what you do: routine, weather, festivities and the phone's reactions.")
                }

                Section {
                    NavigationLink {
                        BackupView()
                    } label: {
                        Label("Backup and import", systemImage: "externaldrive.fill")
                    }
                    .accessibilityIdentifier("backup.settings")
                } footer: {
                    Text("Save your pets in a file, or bring them from another iPhone.")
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

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}
