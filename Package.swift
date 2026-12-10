// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "YTGrab",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "YTGrabCore"),
        .executableTarget(name: "YTGrab", dependencies: ["YTGrabCore"]),
        .testTarget(name: "YTGrabCoreTests", dependencies: ["YTGrabCore"]),
    ]
)
