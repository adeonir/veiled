// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Veiled",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "veiled", targets: ["VeiledCLI"]),
        .library(name: "VeiledCore", targets: ["VeiledCore"]),
    ],
    targets: [
        .target(name: "VeiledCore"),
        .executableTarget(name: "VeiledCLI", dependencies: ["VeiledCore"]),
        .testTarget(name: "VeiledCLITests", dependencies: ["VeiledCLI"]),
        .testTarget(name: "VeiledCoreTests", dependencies: ["VeiledCore"]),
    ]
)
