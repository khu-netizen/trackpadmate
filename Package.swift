// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "trackpadmate",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "trackpadmate", targets: ["trackpadmate"]),
    ],
    targets: [
        // Thin C bridge over Apple's private MultitouchSupport framework (loaded with dlopen).
        .target(name: "CMultitouch"),
        // Gestures, recognizers, actions and config: everything testable without a trackpad.
        .target(name: "TrackpadMateCore", dependencies: ["CMultitouch"]),
        .executableTarget(name: "trackpadmate", dependencies: ["TrackpadMateCore"]),
        .testTarget(name: "TrackpadMateCoreTests", dependencies: ["TrackpadMateCore"], resources: [.copy("Fixtures")]),
    ]
)
