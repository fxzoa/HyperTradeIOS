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
    dependencies: [
        .package(url: "https://github.com/21-DOT-DEV/swift-secp256k1", .upToNextMinor(from: "0.21.1"))
    ],
    targets: [
        .target(
            name: "HyperTradeCore",
            dependencies: [
                .product(name: "P256K", package: "swift-secp256k1")
            ],
            path: "Sources/HyperTradeIOS/Core"
        ),
        .testTarget(
            name: "HyperTradeCoreTests",
            dependencies: ["HyperTradeCore"],
            path: "Tests/HyperTradeCoreTests"
        )
    ]
)
