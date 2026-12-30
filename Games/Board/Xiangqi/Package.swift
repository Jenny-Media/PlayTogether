// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "XiangqiCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "XiangqiCore", targets: ["XiangqiCore"]),
    ],
    dependencies: [.package(path: "../../../Packages/BoardKit")],
    targets: [
        .target(
            name: "XiangqiCore", dependencies: ["BoardKit"],
            resources: [.copy("xiangqi-c07e94a5c7cb.nnue")]
        ),
        .testTarget(name: "XiangqiCoreTests", dependencies: ["XiangqiCore", "BoardKit"]),
    ]
)
