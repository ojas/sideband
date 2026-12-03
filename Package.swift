// swift-tools-version: 5.9
import PackageDescription

var products: [Product] = []
var targets: [Target] = [
    .target(name: "SidebandCore"),
    .testTarget(name: "SidebandCoreTests", dependencies: ["SidebandCore"])
]
#if os(macOS)
products.append(.executable(name: "Sideband", targets: ["Sideband"]))
targets.append(.executableTarget(name: "Sideband", dependencies: ["SidebandCore"]))
targets.append(.testTarget(name: "SidebandAppTests", dependencies: ["Sideband", "SidebandCore"]))
#endif

let package = Package(
    name: "Sideband",
    platforms: [.macOS(.v14)],
    products: products,
    targets: targets
)
