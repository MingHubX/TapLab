// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TapLab",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "TapLab", resources: [.process("Samples")]),
        .testTarget(name: "TapLabTests", dependencies: ["TapLab"])
    ]
)
