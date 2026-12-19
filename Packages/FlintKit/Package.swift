// swift-tools-version:6.4
import PackageDescription

let package = Package(
    name: "FlintKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FlintKit", targets: ["FlintKit"])],
    dependencies: [.package(url: "https://github.com/thesysdev/openui", from: "1.3.0")],
    targets: [
        .target(name: "FlintKit", dependencies: [.product(name: "OpenUI", package: "openui"),
                                                  .product(name: "OpenUILang", package: "openui")],
                exclude: ["API/FlintCanvas.swift.contract"],
                resources: [.process("Resources")],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "FlintKitTests", dependencies: ["FlintKit", .product(name: "OpenUILang", package: "openui")]),
    ]
)
