// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CableSpec",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "CableSpec",
            path: "Sources/CableSpec",
            linkerSettings: [.linkedFramework("IOKit")]
        )
    ]
)
