// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "IPAHelper",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "IPAHelper", targets: ["IPAHelper"]),
        .library(name: "IPAHelperCore", targets: ["IPAHelperCore"])
    ],
    targets: [
        .target(name: "IPAHelperCore"),
        .executableTarget(
            name: "IPAHelper",
            dependencies: ["IPAHelperCore"],
            exclude: ["Assets.xcassets"]
        ),
        .testTarget(
            name: "IPAHelperCoreTests",
            dependencies: ["IPAHelperCore"]
        )
    ]
)
