// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchHub",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic, no UI: everything here is unit-tested.
        .target(name: "NotchHubCore", path: "Sources/NotchHubCore"),
        // The app: notch window, SwiftUI views, system glue.
        .executableTarget(
            name: "NotchHub",
            dependencies: ["NotchHubCore"],
            path: "Sources/NotchHub"
        ),
        .testTarget(
            name: "NotchHubCoreTests",
            dependencies: ["NotchHubCore"],
            path: "Tests/NotchHubCoreTests"
        ),
    ]
)
