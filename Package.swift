// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SkillsManager",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "SkillsCore", targets: ["SkillsCore"]),
        .executable(name: "SkillsManagerApp", targets: ["SkillsManagerApp"])
    ],
    targets: [
        .target(name: "SkillsCore"),
        .executableTarget(name: "SkillsManagerApp", dependencies: ["SkillsCore"]),
        .testTarget(name: "SkillsCoreTests", dependencies: ["SkillsCore"])
    ]
)
