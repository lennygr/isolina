// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PetCore",
    defaultLocalization: "en",
    platforms: [.iOS("26.0"), .macOS("15.0")],
    products: [
        // Platform-independent model and logic (Foundation only).
        .library(name: "PetCore", targets: ["PetCore"]),
        // SwiftUI / CoreGraphics renderers, animators and Live Activity views.
        .library(name: "PetCoreUI", targets: ["PetCoreUI"]),
        // macOS tool used by CI to render PNG/GIF previews of every pet.
        .executable(name: "PetPreviews", targets: ["PetPreviews"]),
    ],
    targets: [
        .target(name: "PetCore"),
        .target(name: "PetCoreUI", dependencies: ["PetCore"]),
        .executableTarget(name: "PetPreviews", dependencies: ["PetCore", "PetCoreUI"]),
        .testTarget(name: "PetCoreTests", dependencies: ["PetCore"]),
        .testTarget(name: "PetCoreUITests", dependencies: ["PetCore", "PetCoreUI"]),
    ]
)
