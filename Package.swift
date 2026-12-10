// swift-tools-version:6.0
import PackageDescription

// SwitcherCore (model layer) builds everywhere, so its tests also run on Linux.
// SwitcherKit (data layer) and CommandTab (UI layer) are macOS only.
var products: [Product] = [
    .library(name: "SwitcherCore", targets: ["SwitcherCore"]),
]

var targets: [Target] = [
    .target(
        name: "SwitcherCore",
        path: "Sources/SwitcherCore"
    ),
    .testTarget(
        name: "SwitcherCoreTests",
        dependencies: ["SwitcherCore"],
        path: "Tests/SwitcherCoreTests"
    ),
]

#if os(macOS)
products.append(.executable(name: "CommandTab", targets: ["CommandTab"]))
targets += [
    .target(
        name: "SwitcherKit",
        dependencies: ["SwitcherCore"],
        path: "Sources/SwitcherKit",
        swiftSettings: [
            .swiftLanguageMode(.v5),
            .enableUpcomingFeature("StrictConcurrency"),
        ],
        linkerSettings: [
            .linkedFramework("AppKit"),
            .linkedFramework("ApplicationServices"),
            .linkedFramework("CoreGraphics"),
            .linkedFramework("ScreenCaptureKit"),
        ]
    ),
    .executableTarget(
        name: "CommandTab",
        dependencies: ["SwitcherCore", "SwitcherKit"],
        path: "Sources/CommandTab",
        swiftSettings: [
            .swiftLanguageMode(.v5),
            .enableUpcomingFeature("StrictConcurrency"),
        ],
        linkerSettings: [
            .linkedFramework("AppKit"),
            .linkedFramework("SwiftUI"),
            .linkedFramework("ServiceManagement"),
        ]
    ),
]
#endif

let package = Package(
    name: "CommandTab",
    platforms: [.macOS(.v14)],
    products: products,
    targets: targets
)
