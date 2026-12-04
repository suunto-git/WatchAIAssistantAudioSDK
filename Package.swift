// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WatchAIAssistantAudioSDK",
    platforms: [.iOS(.v16)],
    products: [.library(name: "WatchAIAssistantAudioSDK", targets: ["WatchAIAssistantAudioSDK"])],
    dependencies: [.package(url: "https://github.com/alta/swift-opus.git", exact: "0.0.2")],
    targets: [
        .target(
            name: "WatchAIAssistantAudioSDK",
            dependencies: ["nuisdk", "WatchAIAssistantAudioInterop", .product(name: "Copus", package: "swift-opus")]
        ),
        .target(
            name: "WatchAIAssistantAudioInterop",
            dependencies: ["nuisdk", .product(name: "Copus", package: "swift-opus")]
        ),
        .binaryTarget(name: "nuisdk", path: "Vendor/nuisdk.xcframework")
    ]
)
