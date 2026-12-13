// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BPBridgeCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "BPBridgeCore", targets: ["BPBridgeCore"])
    ],
    targets: [
        .target(name: "BPBridgeCore"),
        .testTarget(
            name: "BPBridgeCoreTests",
            dependencies: ["BPBridgeCore"],
            resources: [.copy("Fixtures")]
        )
    ]
)
