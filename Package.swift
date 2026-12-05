// swift-tools-version: 6.0
import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "CancelPrevious",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "CancelPrevious", targets: ["CancelPrevious"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "600.0.0"),
    ],
    targets: [
        .macro(
            name: "CancelPreviousMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        .target(name: "CancelPrevious", dependencies: ["CancelPreviousMacros"]),
        .executableTarget(name: "Client", dependencies: ["CancelPrevious"]),
        .testTarget(
            name: "CancelPreviousTests",
            dependencies: [
                "CancelPrevious",
                "CancelPreviousMacros",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
    ]
)
