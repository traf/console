// swift-tools-version: 6.2
import PackageDescription

// Built by make.sh, from copies of the app's sources in build/.
let package = Package(
    name: "Render", platforms: [.macOS(.v26)],
    targets: [.target(name: "ConsoleKit"), .executableTarget(name: "Render", dependencies: ["ConsoleKit"])])
