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
        .target(
            name: "NotionDIYEditor",
            dependencies: ["NotionDIYCore"],
            path: "Sources/NotionDIYEditor"
        ),
        .executableTarget(
            name: "NotionDIY",
            dependencies: ["NotionDIYCore", "NotionDIYEditor"],
            path: "Sources/NotionDIY",
            resources: [
                .copy("Resources/DesignRenderer")
            ]
        ),
        .executableTarget(
            name: "NotionDIYModelChecks",
            dependencies: ["NotionDIYCore", "NotionDIYEditor"],
            path: "Tests/NotionDIYModelChecks",
            exclude: ["Fixtures"]
        )
    ]
)
