// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Veiled",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "veiled", targets: ["VeiledCLI"]),
        .executable(name: "VeiledAgent", targets: ["VeiledAgent"]),
        .library(name: "VeiledCore", targets: ["VeiledCore"]),
    ],
    targets: [
        .target(name: "VeiledCore"),
        .executableTarget(name: "VeiledCLI", dependencies: ["VeiledCore"]),
        .executableTarget(name: "VeiledAgent", dependencies: ["VeiledCore"]),
        .testTarget(name: "VeiledAgentTests", dependencies: ["VeiledAgent", "VeiledCore"]),
        .testTarget(name: "VeiledCLITests", dependencies: ["VeiledCLI"]),
        .testTarget(name: "VeiledCoreTests", dependencies: ["VeiledCore"]),
    ]
)
