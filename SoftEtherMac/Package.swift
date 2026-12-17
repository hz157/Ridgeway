// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SoftEtherMac",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SoftEtherMac", targets: ["SoftEtherMac"]),
        .library(name: "SoftEtherCore", targets: ["SoftEtherCore"]),
    ],
    targets: [
        .target(
            name: "SoftEtherCore",
            path: "Sources/SoftEtherCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "SoftEtherMac",
            dependencies: ["SoftEtherCore"],
            path: "Sources/SoftEtherMac",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SoftEtherCoreTests",
            dependencies: ["SoftEtherCore"],
            path: "Tests/SoftEtherCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
