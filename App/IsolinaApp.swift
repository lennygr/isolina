import PetCoreUI
import SwiftUI

/// Pulse font state of the app process at launch (Diagnostics): before and
/// after an explicit registration with CoreText.
@MainActor
enum LaunchFontReport {
    static var before: [PulseFonts.Check] = []
    static var registrations: [PulseFonts.Registration] = []
}

@main
struct IsolinaApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller = PetActivityController.shared
    @State private var library = PetLibraryStore.shared
    @State private var day = DayController.shared

    init() {
        // `UIAppFonts` should have registered them already (error 105); if iOS
        // refused a file, the error says why.
        LaunchFontReport.before = PulseFonts.checks + PulseFonts.fastChecks
        LaunchFontReport.registrations = PulseFonts.registerBundled(in: .main)
        LegacySoundCleanup.runOnce()
        PetActivityController.addSamplePets()
        CpuLog.startIfAsked()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(controller)
                .environment(library)
                .environment(day)
                .fontDesign(.rounded)
                .tint(Theme.rose)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    // UI tests: a fresh activity at every launch (replaces the previous one).
                    if UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestAutoStart) {
                        await controller.start(animation: PetActivityController.uiTestScenario() ?? .idle)
                        if UserDefaults.standard.bool(forKey: AppSettings.Key.uiTestPerfSweep) {
                            await controller.perfSweep()
                        }
                    }
                    if DayController.isActive {
                        DayController.shared.appBecameActive()
                        await DayController.shared.updateWeather(force: false)
                    }
                    await controller.appBecameActive()
                    WidgetFeed.publish()
                }
            } else if phase == .background {
                WidgetFeed.publish()
                if DayController.isActive { DayController.shared.appWentToBackground() }
            }
        }
        // Woken in the background: the pet's day goes on with the app closed.
        .backgroundTask(.appRefresh(DayController.refreshTaskID)) {
            await DayController.shared.backgroundRefresh()
        }
    }
}
