// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Connectivity",
    platforms: [
        .iOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(
            name: "Connectivity",
            targets: ["Connectivity"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/kvaDrug/ConsoleLog.git", from: "1.0.1"),
        .package(url: "https://github.com/kvaDrug/FileStorage.git", from: "1.0.0"),
    ],
    targets: [
        .target(
            name: "Connectivity",
            dependencies: [
                "ConsoleLog",
                "FileStorage",
            ]
        ),
        .testTarget(
            name: "ConnectivityTests",
            dependencies: ["Connectivity"]
        ),
    ]
)
