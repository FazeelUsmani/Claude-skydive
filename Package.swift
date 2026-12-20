// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClaudeComputerUse",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "ClaudeComputerUse"),
        .testTarget(name: "ClaudeComputerUseTests", dependencies: ["ClaudeComputerUse"])
    ]
)
