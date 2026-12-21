// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChirpType",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "VoiceCore", targets: ["VoiceCore"]),
        .executable(name: "ChirpType", targets: ["ChirpType"])
    ],
    targets: [
        .target(
            name: "VoiceCore",
            path: "Sources/VoiceCore"
        ),
        .executableTarget(
            name: "ChirpType",
            dependencies: ["VoiceCore"],
            path: "Sources/VoiceApp"
        ),
        .testTarget(
            name: "VoiceCoreTests",
            dependencies: ["VoiceCore"],
            path: "Tests/VoiceCoreTests"
        )
    ]
)
