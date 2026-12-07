// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CommonplaceCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CommonplaceCore", targets: ["CommonplaceCore"])
    ],
    targets: [
        .target(
            name: "CommonplaceCore",
            resources: [.copy("Map/Resources/MapTemplate.html")]
        ),
        .testTarget(name: "CommonplaceCoreTests", dependencies: ["CommonplaceCore"])
    ]
)
