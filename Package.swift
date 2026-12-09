// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "DealRadar",
    platforms: [.macOS(.v13)],
    targets: [.executableTarget(name: "DealRadar", path: "Sources/DealRadar")]
)
