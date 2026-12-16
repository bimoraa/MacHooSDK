// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "MacHooSDK",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "MacHooSDK",
            targets: ["MacHooSDK"]
        ),
        .library(
            name: "MacHooSDKTesting",
            targets: ["MacHooSDKTesting"]
        ),
    ],
    targets: [
        .target(
            name: "MacHooSDK"
        ),
        .target(
            name: "MacHooSDKTesting",
            dependencies: ["MacHooSDK"]
        ),
        .target(
            name: "PomodoroPlugin",
            dependencies: ["MacHooSDK"],
            path: "Examples/PomodoroPlugin"
        ),
        .testTarget(
            name: "MacHooSDKTests",
            dependencies: [
                "MacHooSDK",
                "MacHooSDKTesting",
                "PomodoroPlugin",
            ]
        ),
    ]
)
