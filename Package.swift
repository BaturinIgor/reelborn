// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Reelborn",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "ReelbornCore", targets: ["ReelbornCore"]),
        .executable(name: "reelsim", targets: ["reelsim"]),
    ],
    targets: [
        .target(name: "ReelbornCore", linkerSettings: [.linkedLibrary("m", .when(platforms: [.linux]))]),
        .executableTarget(name: "reelsim", dependencies: ["ReelbornCore"]),
        .testTarget(name: "ReelbornCoreTests", dependencies: ["ReelbornCore"]),
    ]
)
