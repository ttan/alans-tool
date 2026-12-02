// swift-tools-version:5.9
// Builds the app's matching logic (AlansTool/Core) on its own so it can be unit-tested with `swift test`.
// The app itself is built with AlansTool.xcodeproj.
import PackageDescription

let package = Package(
    name: "AlansToolCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AlansToolCore", targets: ["AlansToolCore"]),
    ],
    targets: [
        .target(name: "AlansToolCore", path: "AlansTool/Core"),
        .testTarget(name: "AlansToolCoreTests", dependencies: ["AlansToolCore"], path: "Tests/AlansToolCoreTests"),
    ]
)
