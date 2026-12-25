// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SharePath",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "sharepath", targets: ["sharepath"]),
        .executable(name: "SharePathMenu", targets: ["SharePathMenu"]),
        .library(name: "SharePathCore", targets: ["SharePathCore"])
    ],
    targets: [
        .target(name: "SharePathCore"),
        .executableTarget(name: "sharepath", dependencies: ["SharePathCore"]),
        .executableTarget(name: "SharePathMenu", dependencies: ["SharePathCore"]),
        .testTarget(name: "SharePathCoreTests", dependencies: ["SharePathCore"])
    ]
)
