// swift-tools-version: 5.9
// Command-line checks for the app's non-UI code (model, preprocessing,
// segmentation, grading, course, progress). Runs on macOS or Linux:
//   cd swift && swift run -c release core-checks
// The app itself is SignSpeak.swiftpm: open that in Xcode or Swift Playgrounds.
import PackageDescription

let package = Package(
    name: "SignSpeakCoreChecks",
    targets: [
        .executableTarget(
            name: "core-checks",
            path: ".",
            exclude: ["tools", "README.md", "Checks/fixtures.json", "SignSpeak.swiftpm/Resources", "SignSpeak.swiftpm/App",
                      "SignSpeak.swiftpm/Assets.xcassets", "SignSpeak.swiftpm/Package.swift"],
            sources: ["SignSpeak.swiftpm/Core", "Checks/main.swift"]
        ),
    ]
)
