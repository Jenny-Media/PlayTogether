// swift-tools-version: 6.0
import PackageDescription

let games = ["Chess", "Go", "Gomoku", "Junqi", "Star", "Xiangqi"]
let package = Package(
    name: "BoardBenchmark",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../../Packages/BoardKit")]
        + games.map { .package(path: "../../../Games/Board/" + $0) },
    targets: [
        .executableTarget(
            name: "BoardBenchmark",
            dependencies: [.product(name: "BoardKit", package: "BoardKit")]
                + games.map { .product(name: $0 + "Core", package: $0) }
        ),
        .testTarget(name: "BoardBenchmarkTests", dependencies: ["BoardBenchmark"])
    ]
)
