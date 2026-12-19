// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AuriEdits",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "AuriCore", targets: ["AuriCore"]),
        .executable(name: "auri-engine", targets: ["auri-engine"]),
    ],
    targets: [
        .target(name: "AuriCore"),
        .executableTarget(name: "auri-engine", dependencies: ["AuriCore"]),
        .testTarget(name: "AuriCoreTests", dependencies: ["AuriCore"]),
    ]
)
