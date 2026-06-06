// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Lexica",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "lexica", targets: ["lexica"]),
        .executable(name: "LexicaAlfred", targets: ["LexicaAlfred"]),
        .executable(name: "LexicaFixtureCheck", targets: ["LexicaFixtureCheck"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.0"),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.13.0")
    ],
    targets: [
        .target(
            name: "LexicaCore",
            dependencies: ["SwiftSoup"]
        ),
        .executableTarget(
            name: "lexica",
            dependencies: [
                "LexicaCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ]
        ),
        .executableTarget(
            name: "LexicaAlfred",
            dependencies: ["LexicaCore"]
        ),
        .executableTarget(
            name: "LexicaFixtureCheck",
            dependencies: ["LexicaCore"]
        ),
        .testTarget(
            name: "LexicaCoreTests",
            dependencies: ["LexicaCore"],
            swiftSettings: [
                .unsafeFlags([
                    "-Xfrontend", "-disable-cross-import-overlays",
                    "-F", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                    "-I", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks/Testing.framework/Versions/A/Modules",
                    "-I", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks/_Testing_Foundation.framework/Versions/A/Modules"
                ])
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-F", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                    "-framework", "Testing",
                    "-Xlinker", "-rpath",
                    "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
                ])
            ]
        )
    ]
)
