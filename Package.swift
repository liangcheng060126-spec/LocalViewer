// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LocalViewerReaderCore",
    platforms: [.macOS(.v12)],
    products: [.library(name: "ReaderCore", targets: ["ReaderCore"])],
    targets: [
        .target(name: "ReaderCore", path: "Core"),
        .testTarget(name: "ReaderCoreTests", dependencies: ["ReaderCore"], path: "Tests/ReaderCoreTests")
    ],
    swiftLanguageVersions: [.v5]
)
