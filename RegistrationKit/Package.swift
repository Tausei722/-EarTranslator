// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RegistrationKit",
    platforms: [.iOS("18.0"), .macOS(.v14)],
    products: [
        .library(name: "RegistrationKit", targets: ["RegistrationKit"])
    ],
    targets: [
        .target(name: "RegistrationKit"),
        .testTarget(name: "RegistrationKitTests", dependencies: ["RegistrationKit"])
    ]
)
