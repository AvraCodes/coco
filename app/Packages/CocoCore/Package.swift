// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CocoCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "CocoCore", targets: ["CocoCore"]),
        .executable(name: "coco-cli", targets: ["coco-cli"]),
    ],
    targets: [
        .target(name: "CocoCore", resources: [.copy("Resources/Prompts")]),
        .executableTarget(name: "coco-cli", dependencies: ["CocoCore"]),
        .testTarget(name: "CocoCoreTests", dependencies: ["CocoCore"]),
    ]
)
