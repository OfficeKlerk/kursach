// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BuddySmoke",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../ios/Packages/StuddyBuddyKit")],
    targets: [
        .executableTarget(
            name: "BuddySmoke",
            dependencies: [
                .product(name: "Domain", package: "StuddyBuddyKit"),
                .product(name: "APIClient", package: "StuddyBuddyKit"),
                .product(name: "Networking", package: "StuddyBuddyKit")
            ]
        )
    ]
)
