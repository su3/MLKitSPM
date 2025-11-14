// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "STTTextConcatenator",
    platforms: [
        .macOS(.v12), .iOS(.v15)
    ],
    products: [
        .library(
            name: "STTTextConcatenator",
            targets: ["STTTextConcatenator"]
        )
    ],
    targets: [
        .target(
            name: "STTTextConcatenator"
        ),
        .testTarget(
            name: "STTTextConcatenatorTests",
            dependencies: ["STTTextConcatenator"]
        )
    ]
)
