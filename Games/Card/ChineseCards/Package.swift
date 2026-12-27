// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChineseCards",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ChineseCards", targets: ["ChineseCards"])],
    dependencies: [.package(path: "../../../Packages/CardKit")],
    targets: [
        .target(name: "ChineseCards", dependencies: ["CardKit"]),
        .testTarget(name: "ChineseCardsTests", dependencies: ["ChineseCards"]),
    ]
)
