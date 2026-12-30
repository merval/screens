// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CueScreens",
    platforms: [.macOS(.v14)],
    products: [
        // Native Xcode app target reuses the package's bridge and identity modules.
        .library(name: "ScreensSupport", targets: ["ScreensIdentity", "DeckLinkBridge", "NDIBridge", "ScreensCompatibility"]),
        .executable(name: "CueScreens", targets: ["CueScreens"]),
        .executable(name: "cuescreens-mcp", targets: ["CueScreensMCP"]),
    ],
    dependencies: [
        .package(url: "https://github.com/HelloAOLab/bible-api-swift.git", from: "1.16.0"),
        .package(url: "https://github.com/airbnb/lottie-ios.git", from: "4.6.1"),
    ],
    targets: [
        .target(name: "ScreensIdentity"),
        // The Claude connector: a stdio MCP server that forwards to the app.
        .executableTarget(
            name: "CueScreensMCP",
            dependencies: ["ScreensIdentity"],
            path: "Sources/CueScreensMCP",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Blackmagic DeckLink output. Compiles a real driver when the Desktop
        // Video SDK headers are in Vendor/DeckLinkSDK/include, a stub otherwise.
        .target(
            name: "DeckLinkBridge",
            path: "Sources/DeckLinkBridge",
            cxxSettings: [.headerSearchPath("../../Vendor/DeckLinkSDK/include")],
            linkerSettings: [.linkedFramework("CoreFoundation")]
        ),
        // NDI in and out, by loading the NDI runtime at run time (no SDK to build).
        .target(name: "NDIBridge", path: "Sources/NDIBridge"),
        .target(name: "ScreensCompatibility", linkerSettings: [.linkedFramework("CoreImage"), .linkedFramework("Security")]),
        .executableTarget(
            name: "CueScreens",
            dependencies: ["DeckLinkBridge", "NDIBridge", "ScreensIdentity", "ScreensCompatibility", .product(name: "FreeUseBibleAPI", package: "bible-api-swift"), .product(name: "Lottie", package: "lottie-ios")],
            path: "Sources/CueScreens",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("CoreMIDI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Network"),
            ]
        ),
    ]
)
