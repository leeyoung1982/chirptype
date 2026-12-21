// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ButeaVoice",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "VoiceCore", targets: ["VoiceCore"]),
        .executable(name: "ButeaVoice", targets: ["ButeaVoice"])
    ],
    targets: [
        .target(
            name: "VoiceCore",
            path: "Sources/VoiceCore"
        ),
        .executableTarget(
            name: "ButeaVoice",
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
