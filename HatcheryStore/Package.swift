// swift-tools-version: 6.0
import PackageDescription

// Where the app keeps what it knows: SwiftData records, synced through iCloud once the app
// has the iCloud capability, and turned into HatcheryCore's values by its Snapshot.
//
// Apple platforms only, since SwiftData is. The decisions — ordering, duplicates, merging
// two devices' copies — are in HatcheryCore, where they are tested everywhere; this layer
// only saves and fetches.
let package = Package(
    name: "HatcheryStore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HatcheryStore", targets: ["HatcheryStore"]),
    ],
    dependencies: [
        .package(path: "../HatcheryCore"),
    ],
    targets: [
        .target(name: "HatcheryStore", dependencies: [.product(name: "HatcheryCore", package: "HatcheryCore")]),
        .testTarget(name: "HatcheryStoreTests", dependencies: ["HatcheryStore"]),
    ]
)
