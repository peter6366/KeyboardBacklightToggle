// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KeyboardBacklightToggle",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "KeyboardBacklightToggle",
            path: "Sources/KeyboardBacklightToggle"
        )
    ]
)
