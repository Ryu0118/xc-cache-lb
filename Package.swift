// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "xcslot",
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
            dependencies: ["XcslotCLI"],
        ),
        .executableTarget(
            name: "xc-cache-lb",
            dependencies: ["CacheLBCLI"],
        ),
        .target(
            name: "CacheLBCLI",
            dependencies: [
                "CacheLBKit",
                "XcslotCLI",
                "XcslotKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
        ),
        .target(
            name: "CacheLBKit",
            dependencies: [
                "XcslotKit",
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
            ],
        ),
        .target(
            name: "XcslotCLI",
            dependencies: [
                "XcslotKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
            resources: [
                .embedInCode("Resources/SKILL.md"),
            ],
        ),
        .target(
            name: "XcslotKit",
            dependencies: [
                .product(name: "FileManagerProtocol", package: "FileManagerProtocol"),
                .product(name: "ProcessRunning", package: "ProcessRunning"),
                .product(name: "Subprocess", package: "swift-subprocess"),
            ],
        ),
        .target(
            name: "XcslotTestSupport",
            dependencies: [
                "XcslotKit",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
            path: "Tests/XcslotTestSupport",
        ),
        .testTarget(
            name: "CacheLBKitTests",
            dependencies: ["CacheLBKit", "XcslotKit", "XcslotTestSupport"],
        ),
        .testTarget(
            name: "CacheLBIntegrationTests",
            dependencies: [
                "CacheLBCLI",
                "CacheLBKit",
                "XcslotCLI",
                "XcslotKit",
                "XcslotTestSupport",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
        ),
        .testTarget(
            name: "XcslotKitTests",
            dependencies: ["XcslotKit", "XcslotTestSupport"],
        ),
        .testTarget(
            name: "XcslotKitIntegrationTests",
            dependencies: [
                "XcslotKit",
                "XcslotTestSupport",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
                .product(name: "Subprocess", package: "swift-subprocess"),
            ],
        ),
        .testTarget(
            name: "XcslotCLIIntegrationTests",
            dependencies: [
                "XcslotCLI",
                "XcslotKit",
                "XcslotTestSupport",
                .product(name: "ProcessRunning", package: "ProcessRunning"),
            ],
        ),
        .testTarget(
            name: "XcslotCLITests",
            dependencies: ["XcslotCLI", "XcslotKit", "XcslotTestSupport"],
        ),
    ],
)
