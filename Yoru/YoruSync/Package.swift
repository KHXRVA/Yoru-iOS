// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "YoruSync",
    platforms: [.macOS(.v13), .iOS(.v15)],
    products: [.library(name: "YoruSync", targets: ["YoruSync"])],
    dependencies: [.package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0")],
    targets: [
        .target(name: "YoruSync", dependencies: [.product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))], path: "Sources"),
        .testTarget(name: "YoruSyncTests", dependencies: ["YoruSync"], path: "Tests"),
    ]
)
