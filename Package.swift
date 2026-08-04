// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "noise-watch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "noise-watch", targets: ["NoiseWatchCLI"]),
        .library(name: "NoiseWatchCore", targets: ["NoiseWatchCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "NoiseWatchCore",
            dependencies: [],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
            ]
        ),
        .executableTarget(
            name: "NoiseWatchCLI",
            dependencies: [
                "NoiseWatchCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "NoiseWatchCoreTests",
            dependencies: ["NoiseWatchCore"]
        ),
    ]
)
