// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Corde",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CordeKit", path: "Sources/CordeKit"),
        .executableTarget(name: "Corde", dependencies: ["CordeKit"], path: "Sources/Corde", exclude: ["Resources"]),
        .executableTarget(name: "CordeChecks", dependencies: ["CordeKit"], path: "Sources/CordeChecks")
    ]
)
