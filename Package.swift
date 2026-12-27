// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Wes",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "MusicCore", targets: ["MusicCore"]),
        .executable(name: "Wes", targets: ["Wes"])
    ],
    targets: [
        .target(name: "MusicCore"),
        .target(name: "WesSampler", publicHeadersPath: "include"),
        .executableTarget(name: "Wes", dependencies: ["MusicCore", "WesSampler"]),
        .testTarget(name: "MusicCoreTests", dependencies: ["MusicCore", "WesSampler"])
    ]
)
