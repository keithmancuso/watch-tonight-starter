// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "WatchTonightKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .visionOS(.v26)],
    products: [.library(name: "WatchTonightKit", targets: ["WatchTonightKit"])],
    targets: [
        .target(
            name: "WatchTonightKit",
            resources: [.process("Resources")],            // Colors.xcassets, Localizable.xcstrings
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "WatchTonightKitTests",
            dependencies: ["WatchTonightKit"],
            resources: [.copy("Fixtures")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
