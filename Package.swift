// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Lexica",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.0"),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.13.0")
    ],
    targets: [
        .target(
            name: "LexicaCore",
            dependencies: ["SwiftSoup"],
            resources: [.process("Resources/rules.json")]
        ),
        .executableTarget(
            name: "LexicaCLI",
            dependencies: [
                "LexicaCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ]
        ),
        .executableTarget(
            name: "LexicaAlfred",
            dependencies: ["LexicaCore"]
        ),
        .testTarget(
            name: "LexicaCoreTests",
            dependencies: ["LexicaCore"]
        )
    ]
)
