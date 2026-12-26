import SwiftUI

import PetCore
import PetCoreUI

struct RootView: View {
    @State private var showOnboarding = !UserDefaults.standard.bool(forKey: AppSettings.Key.onboardingDone)
    @AppStorage(AppSettings.Key.walk) private var walk = true
    @AppStorage(AppSettings.Key.walkMode) private var walkMode = WalkMode.app.rawValue
    @AppStorage(AppSettings.Key.islandOutline) private var outline = false
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @Environment(PetLibraryStore.self) private var store
    /// 0: Home. A tap on a widget opens it.
    @State private var tab = 0

    var body: some View {
        if UserDefaults.standard.bool(forKey: "uiTestWidgetIsland") {
            IslandWidgetGalleryView()
        } else if UserDefaults.standard.bool(forKey: "uiTestWidgetGallery") {
            WidgetGalleryView()
        } else {
            tabs
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Pet", systemImage: "pawprint.fill") }
                .tag(0)
            LibraryView()
                .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
                .tag(1)
            SettingsView(showOnboarding: $showOnboarding)
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .onOpenURL { url in
            // A widget: the Home. A file (Files, share sheet, AirDrop): the import preview.
            if url.isFileURL { BackupCenter.shared.open(url) } else if url.scheme == "isolina" { tab = 0 }
        }
        .petImports()
        // In the app the island previews animate with code, not with timer masks.
        .environment(\.petLivePreview, true)
        .overlay {
            if (walk || outline) && !showOnboarding {
                IslandWalkOverlay(pet: store.entryOrDefault(id: petID), mode: WalkMode.current(walk: walk, mode: walkMode),
                                  outline: outline)
            }
        }
        // The status bar would sit right where the pet walks.
        .statusBarHidden((walk || outline) && !showOnboarding)
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                UserDefaults.standard.set(true, forKey: AppSettings.Key.onboardingDone)
                showOnboarding = false
            }
            .environment(\.petLivePreview, true)
        }
    }
}
