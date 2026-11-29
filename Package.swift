// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Headroom",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Headroom", targets: ["Headroom"]),
    ],
    targets: [
        // Everything that touches the file system or measures the system.
        // No SwiftUI here, so the safety-critical logic stays testable.
        .target(name: "HeadroomCore", path: "Sources/HeadroomCore"),
        .executableTarget(
            name: "Headroom",
            dependencies: ["HeadroomCore"],
            path: "Sources/Headroom"
        ),
        .testTarget(
            name: "HeadroomCoreTests",
            dependencies: ["HeadroomCore"],
            path: "Tests/HeadroomCoreTests"
        ),
        // Layout and wording in the app itself.
        .testTarget(
            name: "HeadroomAppTests",
            dependencies: ["Headroom"],
            path: "Tests/HeadroomAppTests"
        ),
    ],
    swiftLanguageModes: [.v5]
)
