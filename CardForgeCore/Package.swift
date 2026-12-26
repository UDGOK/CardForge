// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CardForgeCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CardForgeCore", targets: ["CardForgeCore"]),
        .executable(name: "cardforge-render", targets: ["cardforge-render"]),
    ],
    targets: [
        .target(name: "CardForgeCore"),
        .executableTarget(name: "cardforge-render", dependencies: ["CardForgeCore"]),
        .testTarget(name: "CardForgeCoreTests", dependencies: ["CardForgeCore"]),
    ],
    swiftLanguageModes: [.v6]
)
