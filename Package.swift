// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "SpeechDetector",
    platforms: [
        .iOS(.v14)
    ],
    products: [
        .library(
            name: "SpeechDetector",
            targets: ["SpeechDetector"]
        )
    ],
    targets: [
        .target(
            name: "SpeechDetector",
            path: "Sources/SpeechDetector"
        ),
        .testTarget(
            name: "SpeechDetectorTests",
            dependencies: ["SpeechDetector"],
            path: "Tests/SpeechDetectorTests"
        )
    ]
)
