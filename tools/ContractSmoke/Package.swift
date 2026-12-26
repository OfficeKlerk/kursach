// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ContractSmoke",
    platforms: [.macOS(.v14), .iOS(.v17)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-openapi-generator", from: "1.7.0"),
        .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.7.0")
    ],
    targets: [
        .target(
            name: "ContractSmoke",
            dependencies: [.product(name: "OpenAPIRuntime", package: "swift-openapi-runtime")],
            plugins: [.plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator")]
        ),
        .testTarget(name: "ContractSmokeTests", dependencies: ["ContractSmoke"])
    ]
)
