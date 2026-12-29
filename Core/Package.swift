// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ImpulseGateCore",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "ImpulseGateCore", targets: ["ImpulseGateCore"])
    ],
    targets: [
        .target(name: "ImpulseGateCore"),
        .testTarget(
            name: "ImpulseGateCoreTests",
            dependencies: ["ImpulseGateCore"]
        ),
    ]
)
