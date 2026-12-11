import PetCoreUI
import SwiftUI

@main
struct IsolinaApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller = PetActivityController.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(controller)
                .fontDesign(.rounded)
                .tint(Theme.rose)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await controller.appBecameActive() }
            }
        }
    }
}
