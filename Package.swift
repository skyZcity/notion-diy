// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "NotionDIY",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "NotionDIY", targets: ["NotionDIY"]),
        .executable(name: "NotionDIYModelChecks", targets: ["NotionDIYModelChecks"])
    ],
    targets: [
        .target(
            name: "NotionDIYCore",
            path: "Sources/NotionDIYCore"
        ),
        .executableTarget(
            name: "NotionDIY",
            dependencies: ["NotionDIYCore"],
            path: "Sources/NotionDIY"
        ),
        .executableTarget(
            name: "NotionDIYModelChecks",
            dependencies: ["NotionDIYCore"],
            path: "Tests/NotionDIYModelChecks"
        )
    ]
)