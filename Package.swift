// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CleanDr0p",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "CleanDr0p", targets: ["CleanDr0p"]),
        .library(name: "CleanDr0pCore", targets: ["CleanDr0pCore"])
    ],
    targets: [
        .target(
            name: "CleanDr0pCore",
            path: "Sources/CleanDr0pCore"
        ),
        .executableTarget(
            name: "CleanDr0p",
            dependencies: ["CleanDr0pCore"],
            path: "Sources/CleanDr0p"
        ),
        .testTarget(
            name: "CleanDr0pTests",
            dependencies: ["CleanDr0pCore"],
            path: "Tests/CleanDr0pTests"
        )
    ]
)
