// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PiPShift",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "PiPShift", targets: ["PiPShift"])],
    targets: [
        .target(name: "PiPCore"),
        .executableTarget(name: "PiPShift", dependencies: ["PiPCore"]),
        .testTarget(name: "PiPCoreTests", dependencies: ["PiPCore"])
    ]
)
