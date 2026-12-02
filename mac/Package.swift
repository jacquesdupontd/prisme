// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Prisme",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Prisme", targets: ["Prisme"])
    ],
    targets: [
        .executableTarget(
            name: "Prisme",
            path: "Sources/Prisme",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("AVKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("AudioToolbox")
            ]
        )
    ]
)
