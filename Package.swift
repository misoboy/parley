// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Parley",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ParleyCore"),
        .executableTarget(name: "Parley", dependencies: ["ParleyCore"]),
        .testTarget(name: "ParleyCoreTests", dependencies: ["ParleyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
