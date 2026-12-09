// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TabataCore",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v13)],
    products: [.library(name: "TabataCore", targets: ["TabataCore"])],
    targets: [
        .target(name: "TabataCore"),
        .testTarget(name: "TabataCoreTests", dependencies: ["TabataCore"])
    ]
)
