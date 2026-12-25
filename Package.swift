// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WindowCycler",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "WindowCyclerCore"),
        .testTarget(name: "WindowCyclerCoreTests", dependencies: ["WindowCyclerCore"]),
    ]
)
