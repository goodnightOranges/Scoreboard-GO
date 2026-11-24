// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Scoreboard",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "ScoreboardCore", targets: ["ScoreboardCore"])],
    targets: [
        .target(name: "ScoreboardCore"),
        .executableTarget(
            name: "ScoreboardApp",
            dependencies: ["ScoreboardCore"],
            path: "Sources",
            exclude: ["ScoreboardCore", "ScoreboardApp/Assets.xcassets", "ScoreboardApp/LaunchScreen.storyboard"],
            sources: ["ScoreboardApp"],
            resources: [.process("ScoreboardSounds")]
        ),
        .executableTarget(name: "ScoreboardChecks", dependencies: ["ScoreboardCore"], path: "Tests/ScoreboardCoreTests")
    ]
)