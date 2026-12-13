// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Veiled",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VeiledCore", targets: ["VeiledCore"]),
    ],
    targets: [
        .target(name: "VeiledCore"),
        .testTarget(name: "VeiledCoreTests", dependencies: ["VeiledCore"]),
    ]
)
