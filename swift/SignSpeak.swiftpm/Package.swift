// swift-tools-version: 5.9

// SignSpeak: learn ASL with live, on-device sign checks.
// An app playground: open this folder in Xcode or Swift Playgrounds on iPad or Mac.

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "SignSpeak",
    platforms: [
        .iOS("17.0")
    ],
    products: [
        .iOSApplication(
            name: "SignSpeak",
            targets: ["AppModule"],
            bundleIdentifier: "app.signspeak.lessons",
            teamIdentifier: "",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .asset("AppIcon"),
            accentColor: .presetColor(.green),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            capabilities: [
                .camera(purposeString: "SignSpeak watches your hands to check each sign. Video stays on this device and is never saved or sent anywhere.")
            ],
            appCategory: .education
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: ".",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
