// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "alfred-omni-converter",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .library(name: "Core", targets: ["Core"]),
        .executable(name: "alfred-omni", targets: ["alfred-omni"]),
        .executable(name: "goldens", targets: ["goldens"]),
    ],
    targets: [
        .target(
            name: "Core",
            path: "Sources/Core"
        ),
        .executableTarget(
            name: "alfred-omni",
            dependencies: ["Core"],
            path: "Sources/alfred-omni"
        ),
        .executableTarget(
            name: "goldens",
            dependencies: ["Core"],
            path: "Sources/goldens"
        ),
    ]
)
