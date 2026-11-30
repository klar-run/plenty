// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Plenty",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Plenty", targets: ["Plenty"]),
    ],
    targets: [
        // Everything that touches the file system or measures the system.
        // No SwiftUI here, so the safety-critical logic stays testable.
        .target(name: "PlentyCore", path: "Sources/PlentyCore"),
        .executableTarget(
            name: "Plenty",
            dependencies: ["PlentyCore"],
            path: "Sources/Plenty"
        ),
        .testTarget(
            name: "PlentyCoreTests",
            dependencies: ["PlentyCore"],
            path: "Tests/PlentyCoreTests"
        ),
        // Layout and wording in the app itself.
        .testTarget(
            name: "PlentyAppTests",
            dependencies: ["Plenty"],
            path: "Tests/PlentyAppTests"
        ),
    ],
    swiftLanguageModes: [.v5]
)
