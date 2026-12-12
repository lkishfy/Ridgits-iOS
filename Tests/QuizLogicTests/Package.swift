// swift-tools-version:5.9
import PackageDescription

// Command-line tests for the quiz's pure logic. The sources in Sources/QuizLogic are symlinks
// to the app's own files under Ridgits/Quiz, so the tests run the code the app ships.
let package = Package(
    name: "QuizLogicTests",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "QuizLogic", path: "Sources/QuizLogic"),
        .testTarget(
            name: "QuizLogicTests",
            dependencies: ["QuizLogic"],
            path: "Tests/QuizLogicTests",
            exclude: ["Fixtures"]
        ),
    ]
)
