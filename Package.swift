// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OptTab",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "OptTabCore"),
        .executableTarget(name: "OptTab", dependencies: ["OptTabCore"]),
        .testTarget(name: "OptTabCoreTests", dependencies: ["OptTabCore"]),
        .testTarget(name: "OptTabTests", dependencies: ["OptTab", "OptTabCore"]),
        // Developer tool, not part of the app: drives the core against its own fixture windows.
        .executableTarget(name: "LiveTest", dependencies: ["OptTabCore"], path: "Tests/LiveTest"),
    ]
)
