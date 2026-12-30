// swift-tools-version: 6.0
// SPDX-License-Identifier: MIT
import PackageDescription

let package = Package(
    name: "DeepSeekBar",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "DeepSeekBar", targets: ["DeepSeekBar"]),
        .library(name: "DeepSeekBarCore", targets: ["DeepSeekBarCore"]),
    ],
    targets: [
        .target(
            name: "DeepSeekBarCore",
            path: "Sources/DeepSeekBarCore"
        ),
        .executableTarget(
            name: "DeepSeekBar",
            dependencies: ["DeepSeekBarCore"],
            path: "Sources/DeepSeekBar"
        ),
        // Self-contained test runner: the Command Line Tools toolchain ships neither
        // XCTest nor an xctest host, so tests run as a plain executable target.
        .executableTarget(
            name: "DeepSeekBarSelfTest",
            dependencies: ["DeepSeekBarCore"],
            path: "Tests/DeepSeekBarSelfTest"
        ),
    ]
)
