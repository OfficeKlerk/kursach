// swift-tools-version: 6.0
import PackageDescription

let features = ["FeatureAuth", "FeatureSearch", "FeatureChat", "FeatureMeetings", "FeatureProfile", "FeatureHome"]
let modules = ["Domain", "DesignSystem", "APIClient", "Networking", "Persistence"] + features
let package = Package(
    name: "StuddyBuddyKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: modules.map { .library(name: $0, targets: [$0]) },
    targets: [
        .target(name: "Domain"),
        .target(name: "DesignSystem", dependencies: ["Domain"]),
        .target(name: "APIClient"),
        .target(name: "Networking", dependencies: ["Domain", "APIClient"]),
        .target(name: "Persistence", dependencies: ["Domain"]),
        .testTarget(name: "KitTests", dependencies: [
            "Domain", "APIClient", "Networking", "Persistence", "FeatureAuth", "FeatureProfile", "FeatureSearch", "FeatureHome"
        ])
    ] + features.map { .target(name: $0, dependencies: ["Domain", "DesignSystem"]) }
)
