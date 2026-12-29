// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BLEHIDOpenCore",
    defaultLocalization: "zh-Hans",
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
            name: "BLEHIDOpenCore",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "BLEHIDOpenCoreTests",
            dependencies: ["BLEHIDOpenCore"]
        )
    ]
)
