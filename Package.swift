// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sheptune",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift.git", from: "1.1.1"),
    ],
    targets: [
        // Pure logic with no AppKit dependency, so it is unit-testable.
        .target(name: "SheptuneCore"),
        .executableTarget(
            name: "Sheptune",
            dependencies: [
                "SheptuneCore",
                .product(name: "WhisperKit", package: "argmax-oss-swift"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "SheptuneCoreTests", dependencies: ["SheptuneCore"]),
    ]
)
