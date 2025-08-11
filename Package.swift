// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MiraMenuBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "MiraMenuBar",
            targets: ["MiraMenuBar"]
        )
    ],
    targets: [
        .executableTarget(
            name: "MiraMenuBar",
            dependencies: [],
            path: "MiraMenuBar"
        )
    ]
)