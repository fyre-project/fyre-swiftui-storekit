// swift-tools-version: 6.4

import Foundation
import PackageDescription

/// To work on both at once: `FYRE_SWIFTUI=../fyre-swiftui swift test`
let client: Package.Dependency = if let folder = ProcessInfo.processInfo.environment["FYRE_SWIFTUI"] {
    .package(name: "fyre-swiftui", path: folder)
} else {
    .package(url: "https://github.com/fyre-project/fyre-swiftui", branch: "main")
}

let package = Package(
    name: "fyre-swiftui-storekit",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .watchOS(.v26), .visionOS(.v26)],
    products: [
        .library(name: "FyreStoreKit", targets: ["FyreStoreKit"]),
    ],
    dependencies: [client],
    targets: [
        .target(
            name: "FyreStoreKit",
            dependencies: [
                .product(name: "FyreBridge", package: "fyre-swiftui"),
                .product(name: "FyreSwiftUI", package: "fyre-swiftui"),
            ]
        ),
        .testTarget(
            name: "FyreStoreKitTests",
            dependencies: [
                "FyreStoreKit",
                .product(name: "FyreBridge", package: "fyre-swiftui"),
                .product(name: "FyreCraneMock", package: "fyre-swiftui"),
                .product(name: "FyreSwiftUI", package: "fyre-swiftui"),
                .product(name: "FyreTestSupport", package: "fyre-swiftui"),
            ],
            // What the test store sells. Only the tests of the Xcode project have it, because they run in an app.
            exclude: ["Store.storekit"]
        ),
    ]
)
