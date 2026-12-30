// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LimpiaMac",
    defaultLocalization: "es",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "LimpiaMac", targets: ["LimpiaMac"])
    ],
    targets: [
        .executableTarget(
            name: "LimpiaMac",
            path: "Sources/LimpiaMac"
        )
    ]
)
