// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EasyUp",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "EasyUp",
            path: "Sources/EasyUp"
        )
    ]
)
