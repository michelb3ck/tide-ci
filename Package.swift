// swift-tools-version:6.0
import PackageDescription





let package = Package(
    name: "TideCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TideCore", targets: ["TideCore"]),
        .library(name: "TideStore", targets: ["TideStore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(name: "TideCore"),
        .target(name: "TideStore", dependencies: ["TideCore", .product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(name: "TideCoreTests", dependencies: ["TideCore"]),
        .testTarget(name: "TideStoreTests", dependencies: ["TideStore", "TideCore", .product(name: "GRDB", package: "GRDB.swift")]),
    ]
)
