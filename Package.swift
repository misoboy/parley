// swift-tools-version: 6.0
import PackageDescription

var targets: [Target] = [
    .target(name: "ParleyCore"),
    .executableTarget(name: "ParleyCLI", dependencies: ["ParleyCore"]),
    .testTarget(name: "ParleyCoreTests", dependencies: ["ParleyCore"]),
]

// The SwiftUI app needs macOS. The engine and the command-line front end build everywhere.
#if os(macOS)
targets.append(.executableTarget(name: "Parley", dependencies: ["ParleyCore"]))
#endif

let package = Package(
    name: "Parley",
    platforms: [.macOS(.v14)],
    targets: targets,
    swiftLanguageModes: [.v5]
)
