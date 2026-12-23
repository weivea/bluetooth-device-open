// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BLEHIDOpenCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "BLEHIDOpenCore",
            targets: ["BLEHIDOpenCore"]
        )
    ],
    targets: [
        .target(
            name: "BLEHIDOpenCore"
        ),
        .testTarget(
            name: "BLEHIDOpenCoreTests",
            dependencies: ["BLEHIDOpenCore"]
        )
    ]
)
