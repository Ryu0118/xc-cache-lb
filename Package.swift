// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "xc-cache-lb",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .executable(name: "xcslot", targets: ["xcslot"]),
        .executable(name: "xc-cache-lb", targets: ["xc-cache-lb"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
        .package(url: "https://github.com/Ryu0118/FileManagerProtocol", from: "0.1.0"),
        .package(url: "https://github.com/Ryu0118/ProcessRunning", from: "0.3.0"),
        .package(url: "https://github.com/swiftlang/swift-subprocess", from: "1.0.0"),
    ],
    targets: [
        .executableTarget(
            name: "xcslot",
            dependencies: ["SlotCLI"],
        ),
        .executableTarget(
            name: "xc-cache-lb",
            dependencies: ["CacheLBCLI"],
        ),
        .target(
            name: "CacheLBCLI",
            dependencies: [
                "CacheLBKit",
                "SlotCLI",
                "SlotKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
        ),
        .target(
            name: "CacheLBKit",
            dependencies: [
                "SlotKit",
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
            ],
        ),
        .target(
            name: "SlotCLI",
            dependencies: [
                "SlotKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
            resources: [
                .embedInCode("Resources/SKILL.md"),
            ],
        ),
        .target(
            name: "SlotKit",
            dependencies: [
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
                .product(name: "ProcessRunning", package: "ProcessRunning"),
                .product(name: "Subprocess", package: "swift-subprocess"),
            ],
        ),
        .target(
            name: "SlotTestSupport",
            dependencies: [
                "SlotKit",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
            path: "Tests/SlotTestSupport",
        ),
        .testTarget(
            name: "CacheLBKitTests",
            dependencies: ["CacheLBKit", "SlotKit", "SlotTestSupport"],
        ),
        .testTarget(
            name: "CacheLBIntegrationTests",
            dependencies: [
                "CacheLBCLI",
                "CacheLBKit",
                "SlotCLI",
                "SlotKit",
                "SlotTestSupport",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
        ),
        .testTarget(
            name: "SlotKitTests",
            dependencies: ["SlotKit", "SlotTestSupport"],
        ),
        .testTarget(
            name: "SlotKitIntegrationTests",
            dependencies: [
                "SlotKit",
                "SlotTestSupport",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
                .product(name: "Subprocess", package: "swift-subprocess"),
            ],
        ),
        .testTarget(
            name: "SlotCLIIntegrationTests",
            dependencies: [
                "SlotCLI",
                "SlotKit",
                "SlotTestSupport",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
        ),
        .testTarget(
            name: "SlotCLITests",
            dependencies: ["SlotCLI", "SlotKit", "SlotTestSupport"],
        ),
    ],
)
