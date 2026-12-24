// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Coal",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.21.0")
    ],
    targets: [
        .target(name: "Core"),
        .executableTarget(name: "Coal", dependencies: ["Core", "SwiftTerm"]),
        .executableTarget(name: "Checks", dependencies: ["Core"], path: "Tests")
    ],
    swiftLanguageModes: [.v5]
)
