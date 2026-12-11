import SwiftUI

struct RootView: View {
    @State private var showOnboarding = !UserDefaults.standard.bool(forKey: AppSettings.Key.onboardingDone)

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Pet", systemImage: "pawprint.fill") }
            SettingsView(showOnboarding: $showOnboarding)
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                UserDefaults.standard.set(true, forKey: AppSettings.Key.onboardingDone)
                showOnboarding = false
            }
        }
    }
}
