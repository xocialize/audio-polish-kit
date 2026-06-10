// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AudioPolishKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "AudioPolishKit", targets: ["AudioPolishKit"]),
    ],
    targets: [
        .target(
            name: "AudioPolishKit",
            dependencies: [],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .enableExperimentalFeature("StrictConcurrency")
            ],
            linkerSettings: [
                .linkedFramework("Accelerate"),
                .linkedFramework("AVFoundation"),
            ]
        ),
        .testTarget(
            name: "AudioPolishKitTests",
            dependencies: ["AudioPolishKit"],
            resources: [.copy("Fixtures")],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
    ]
)
