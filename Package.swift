// swift-tools-version: 6.0

import Foundation
import PackageDescription

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

let aidIOSPath = ProcessInfo.processInfo.environment["AID_IOS_PATH"] ?? ""
let hasSampleBindings = FileManager.default.fileExists(
    atPath: packageRoot
        .appendingPathComponent(".generated/sample-bindings/SampleClientCoreBindings/sample_client_core.swift")
        .path
)

let aidIOSDependency: Package.Dependency
let aidIOSPackageIdentity: String

if !aidIOSPath.isEmpty {
    aidIOSDependency = .package(path: aidIOSPath)
    aidIOSPackageIdentity = URL(fileURLWithPath: aidIOSPath).lastPathComponent
} else {
    aidIOSDependency = .package(
        url: "https://github.com/aid-mvvm/aid-ios.git",
        revision: "b97c139897b861d8c3e6e0f114ba67570f4c1437"
    )
    aidIOSPackageIdentity = "aid-ios"
}

let aidIOSProduct = Target.Dependency.product(
    name: "AIDIOS",
    package: aidIOSPackageIdentity
)

var targets: [Target] = [
    .target(
        name: "AIDDesktop",
        dependencies: [aidIOSProduct]
    ),
    .testTarget(
        name: "AIDDesktopTests",
        dependencies: ["AIDDesktop", aidIOSProduct]
    ),
]

var products: [Product] = [
    .library(
        name: "AIDDesktop",
        targets: ["AIDDesktop"]
    ),
]

if hasSampleBindings {
    products.append(
        .library(
            name: "DesktopItemsSampleApp",
            targets: ["DesktopItemsSampleApp"]
        )
    )

    let libDir = packageRoot
        .appendingPathComponent(".generated/sample-bindings/lib")
        .path

    targets.append(contentsOf: [
        .target(
            name: "CSampleClientCoreFFI",
            dependencies: [],
            path: ".generated/sample-bindings/CSampleClientCoreFFI",
            publicHeadersPath: "include"
        ),
        .target(
            name: "SampleClientCoreBindings",
            dependencies: ["CSampleClientCoreFFI"],
            path: ".generated/sample-bindings/SampleClientCoreBindings",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-L", libDir,
                    "-lsample_client_core",
                    "-Xlinker", "-rpath", "-Xlinker", libDir,
                ]),
            ]
        ),
        .testTarget(
            name: "SampleBindingsTests",
            dependencies: ["AIDDesktop", aidIOSProduct, "SampleClientCoreBindings"],
            path: "Tests/SampleBindingsTests"
        ),
        .target(
            name: "DesktopItemsSampleApp",
            dependencies: ["AIDDesktop", aidIOSProduct, "SampleClientCoreBindings"],
            path: "Examples/DesktopItemsSampleApp/Sources/DesktopItemsSampleApp"
        ),
        .executableTarget(
            name: "DesktopItemsSampleAppRunner",
            dependencies: ["AIDDesktop", aidIOSProduct, "DesktopItemsSampleApp"],
            path: "Examples/DesktopItemsSampleApp/App"
        ),
        .testTarget(
            name: "DesktopItemsSampleAppTests",
            dependencies: ["AIDDesktop", aidIOSProduct, "SampleClientCoreBindings", "DesktopItemsSampleApp"],
            path: "Examples/DesktopItemsSampleApp/Tests/DesktopItemsSampleAppTests"
        ),
    ])
}

let package = Package(
    name: "AIDDesktop",
    platforms: [
        .macOS(.v13),
    ],
    products: products,
    dependencies: [
        aidIOSDependency,
    ],
    targets: targets
)
