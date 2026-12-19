// swift-tools-version:5.9
import PackageDescription

// App Auri Edits para Mac: biblioteca de câmeras, calibração, ajustes do motor e histórico.
// Compile pelo "Compilar Auri Edits.command" na pasta principal.
let package = Package(
    name: "AuriEditsApp",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../engine")],
    targets: [
        .executableTarget(
            name: "AuriEditsApp",
            dependencies: [.product(name: "AuriCore", package: "engine")]
        ),
    ]
)
