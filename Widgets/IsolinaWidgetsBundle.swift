import PetCoreUI
import SwiftUI
import WidgetKit

@main
struct IsolinaWidgetsBundle: WidgetBundle {
    init() {
        // Same fonts as `UIAppFonts`, registered explicitly: if the extension
        // still cannot use them, the pet falls back to still poses.
        _ = PulseFonts.registerBundled(in: .main)
    }

    var body: some Widget {
        PetLiveActivity()
        PetHomeWidget()
    }
}
