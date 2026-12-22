// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AuriEdits",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "auri-engine", targets: ["auri-engine"]),
    ],
    targets: [
        .target(name: "AuriCore"),
        .executableTarget(name: "auri-engine", dependencies: ["AuriCore"]),
        .testTarget(name: "AuriCoreTests", dependencies: ["AuriCore"]),
    ]
)
