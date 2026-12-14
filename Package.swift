// swift-tools-version: 6.0
import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "ExclusiveTask",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "ExclusiveTask", targets: ["ExclusiveTask"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "600.0.0"),
    ],
    targets: [
        .macro(
            name: "ExclusiveTaskMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        .target(name: "ExclusiveTask", dependencies: ["ExclusiveTaskMacros"]),
        .executableTarget(name: "Client", dependencies: ["ExclusiveTask"]),
        .testTarget(
            name: "ExclusiveTaskTests",
            dependencies: [
                "ExclusiveTask",
                "ExclusiveTaskMacros",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
    ]
)
