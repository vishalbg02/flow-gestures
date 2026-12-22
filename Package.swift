// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "FLOW",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "FlowCore"),
        .executableTarget(name: "Flow", dependencies: ["FlowCore"]),
        .testTarget(name: "FlowCoreTests", dependencies: ["FlowCore"]),
        .testTarget(name: "FlowLayoutTests", dependencies: ["Flow", "FlowCore"])
    ],
    swiftLanguageModes: [.v5]
)
