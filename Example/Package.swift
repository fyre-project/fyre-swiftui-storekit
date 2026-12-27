// swift-tools-version: 6.4

import Foundation
import PackageDescription

/// The same switch as in the package around this one.
let client: Package.Dependency = if let folder = ProcessInfo.processInfo.environment["FYRE_SWIFTUI"] {
    .package(name: "fyre-swiftui", path: folder)
} else {
    .package(url: "https://github.com/fyre-project/fyre-swiftui", branch: "main")
}

let package = Package(
    name: "ExamplePages",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .watchOS(.v26), .visionOS(.v26)],
    products: [
        .library(name: "ExamplePages", targets: ["ExamplePages"]),
        // What the tests of the Xcode project link. The project itself cannot ask for `FYRE_SWIFTUI`.
        .library(name: "TestLibraries", targets: ["TestLibraries"]),
    ],
    dependencies: [.package(name: "fyre-swiftui-storekit", path: ".."), client],
    targets: [
        .target(
            name: "ExamplePages",
            dependencies: [
                .product(name: "FyreStoreKit", package: "fyre-swiftui-storekit"),
                .product(name: "FyreCraneMock", package: "fyre-swiftui"),
                .product(name: "FyreSwiftUI", package: "fyre-swiftui"),
            ],
            resources: [.copy("Pages")]
        ),
        .target(
            name: "TestLibraries",
            dependencies: [
                .product(name: "FyreStoreKit", package: "fyre-swiftui-storekit"),
                .product(name: "FyreBridge", package: "fyre-swiftui"),
                .product(name: "FyreCraneMock", package: "fyre-swiftui"),
                .product(name: "FyreSwiftUI", package: "fyre-swiftui"),
                .product(name: "FyreTestSupport", package: "fyre-swiftui"),
            ]
        ),
    ]
)
