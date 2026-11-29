// swift-tools-version: 6.0
import PackageDescription

// The app's rules, with no UI: the hatchery, the room's catalogue, when a task falls,
// the day page's order, the report and the streak. A package of its own so it builds
// and tests anywhere Swift runs — on a Mac, in CI, and on Linux — without the app.
let package = Package(
    name: "HatcheryCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HatcheryCore", targets: ["HatcheryCore"]),
    ],
    targets: [
        .target(name: "HatcheryCore"),
        .testTarget(
            name: "HatcheryCoreTests",
            dependencies: ["HatcheryCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
