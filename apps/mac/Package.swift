// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Console",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Console", targets: ["Console"]),
        .executable(name: "ConsoleStimHelper", targets: ["StimHelper"]),
    ],
    targets: [
        // The app: menu bar, panel and lifecycle. Knows utilities only through ConsoleKit.
        .executableTarget(
            name: "Console", dependencies: ["ConsoleKit", "Stim", "Tools", "Hide", "Activity", "Usage", "Storage"]),
        // The contract every utility implements, plus shared icons and permissions.
        .target(name: "ConsoleKit"),

        // Utilities, one folder each under Sources/Utilities.
        .target(name: "Stim", dependencies: ["ConsoleKit", "StimSupport"], path: "Sources/Utilities/Stim/Utility"),
        .executableTarget(
            name: "StimHelper", dependencies: ["StimSupport"], path: "Sources/Utilities/Stim/Helper",
            exclude: ["systems.visual.console.stim.plist"]),
        .target(name: "StimSupport", path: "Sources/Utilities/Stim/Support"),
        .target(name: "Tools", dependencies: ["ConsoleKit"], path: "Sources/Utilities/Tools"),
        .target(name: "Hide", dependencies: ["ConsoleKit"], path: "Sources/Utilities/Hide"),
        .target(name: "Activity", dependencies: ["ConsoleKit"], path: "Sources/Utilities/Activity"),
        .target(name: "Usage", dependencies: ["ConsoleKit"], path: "Sources/Utilities/Usage"),
        .target(name: "Storage", dependencies: ["ConsoleKit"], path: "Sources/Utilities/Storage"),

        .testTarget(
            name: "ConsoleTests",
            dependencies: ["Console", "ConsoleKit", "Activity", "Usage", "Tools", "Hide", "Storage", "Stim"],
            path: "Tests"),
    ]
)
