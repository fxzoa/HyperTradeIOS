// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "HyperTradeIOS",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "HyperTradeCore",
            targets: ["HyperTradeCore"]
        )
    ],
    targets: [
        .target(
            name: "HyperTradeCore",
            path: "Sources/HyperTradeIOS/Core"
        ),
        .testTarget(
            name: "HyperTradeCoreTests",
            dependencies: ["HyperTradeCore"],
            path: "Tests/HyperTradeCoreTests"
        )
    ]
)
