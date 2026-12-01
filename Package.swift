// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Escoba",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "EscobaCore"),
        .executableTarget(name: "Escoba", dependencies: ["EscobaCore"]),
    ]
)
