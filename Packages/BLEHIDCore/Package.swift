// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BLEHIDCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "BLEHIDCore",
            targets: ["BLEHIDCore"]
        )
    ],
    targets: [
        .target(
            name: "BLEHIDCore"
        ),
        .testTarget(
            name: "BLEHIDCoreTests",
            dependencies: ["BLEHIDCore"]
        )
    ]
)
