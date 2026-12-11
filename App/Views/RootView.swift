import SwiftUI

import PetCore
import PetCoreUI

struct RootView: View {
    @State private var showOnboarding = !UserDefaults.standard.bool(forKey: AppSettings.Key.onboardingDone)
    @AppStorage(AppSettings.Key.walk) private var walk = true
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Pet", systemImage: "pawprint.fill") }
            SettingsView(showOnboarding: $showOnboarding)
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        // In the app the island previews animate with code, not with timer masks.
        .environment(\.petLivePreview, true)
        .overlay {
            if walk && !showOnboarding {
                IslandWalkOverlay(pet: BuiltInPets.definition(id: petID) ?? BuiltInPets.nuvola)
            }
        }
        // The status bar would sit right where the pet walks.
        .statusBarHidden(walk && !showOnboarding)
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                UserDefaults.standard.set(true, forKey: AppSettings.Key.onboardingDone)
                showOnboarding = false
            }
            .environment(\.petLivePreview, true)
        }
    }
}
