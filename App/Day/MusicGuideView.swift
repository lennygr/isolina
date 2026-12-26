import UIKit
import PetCoreUI
import SwiftUI

/// How to make the pet dance with the app closed: iOS tells no app when
/// music starts, so two Shortcuts automations do it.
struct MusicGuideView: View {
    var body: some View {
        List {
            Section {
                Text("With the app open, the pet dances by itself while music plays from another app, and goes back to automatic 30 seconds after it stops. With the app closed iOS does not tell apps about music: two automations of the Shortcuts app do it.")
            }
            Section {
                step(1, "Open the Shortcuts app and tap Automation, then New Automation.")
                step(2, "Choose App, then pick Spotify, Music or YouTube Music (as many as you like).")
                step(3, "Select Is Opened and Run Immediately, then tap Next.")
                step(4, "Add the action Isolina › Dance to the music, then Done.")
            } header: {
                Text("When I open the music app")
            }
            Section {
                step(1, "New Automation › App, the same music apps.")
                step(2, "Select Is Closed and Run Immediately.")
                step(3, "Add the action Isolina › Pet on automatic, then Done.")
            } header: {
                Text("When I close it")
            } footer: {
                Text("The automations run on the iPhone. Nothing about your music leaves it.")
            }
            Section {
                Button {
                    if let url = URL(string: "shortcuts://") { UIApplication.shared.open(url) }
                } label: {
                    Label("Open Shortcuts", systemImage: "square.2.layers.3d")
                }
            }
        }
        .navigationTitle(Text("Dance with your music"))
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "\(n).")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.rose)
            Text(text)
        }
    }
}
