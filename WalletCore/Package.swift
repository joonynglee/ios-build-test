// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WalletCore",
    // 앱의 최소 버전과 같다(App/project.yml).
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "WalletCore", targets: ["WalletCore"])
    ],
    targets: [
        .target(name: "WalletCore"),
        .testTarget(name: "WalletCoreTests", dependencies: ["WalletCore"]),
    ]
)
