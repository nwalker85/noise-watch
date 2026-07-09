// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "noise-watch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "noise-watch", targets: ["NoiseWatch"])
    ],
    targets: [
        .executableTarget(
            name: "NoiseWatch",
            path: "Sources/NoiseWatch"
        )
    ]
)
