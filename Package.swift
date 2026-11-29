// swift-tools-version: 5.9
// UDaInkPrompt — 吾道墨引
// A prompt-driven AI novel studio for macOS.

import PackageDescription

let package = Package(
    name: "UDaInkPrompt",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "UDaInkPrompt", targets: ["UDaInkPromptApp"]),
        .library(name: "UDaInkPromptCore", targets: ["UDaInkPromptCore"]),
        .library(name: "UDaInkPromptAI", targets: ["UDaInkPromptAI"]),
    ],
    targets: [
        .target(
            name: "UDaInkPromptCore",
            path: "Sources/UDaInkPromptCore",
            linkerSettings: [
                .linkedFramework("Security")
            ]
        ),
        .target(
            name: "UDaInkPromptAI",
            dependencies: ["UDaInkPromptCore"],
            path: "Sources/UDaInkPromptAI",
            linkerSettings: [
                .linkedFramework("Security")
            ]
        ),
        .target(
            name: "UDaInkPromptUI",
            dependencies: ["UDaInkPromptCore", "UDaInkPromptAI"],
            path: "Sources/UDaInkPromptUI"
        ),
        .executableTarget(
            name: "UDaInkPromptApp",
            dependencies: ["UDaInkPromptUI", "UDaInkPromptAI", "UDaInkPromptCore"],
            path: "Sources/UDaInkPromptApp"
        ),
        .testTarget(
            name: "UDaInkPromptCoreTests",
            dependencies: ["UDaInkPromptCore"],
            path: "Tests/UDaInkPromptCoreTests"
        ),
        .testTarget(
            name: "UDaInkPromptAITests",
            dependencies: ["UDaInkPromptAI", "UDaInkPromptCore"],
            path: "Tests/UDaInkPromptAITests"
        ),
        .testTarget(
            name: "UDaInkPromptUITests",
            dependencies: ["UDaInkPromptUI", "UDaInkPromptAI", "UDaInkPromptCore"],
            path: "Tests/UDaInkPromptUITests"
        ),
    ]
)
