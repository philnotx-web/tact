// swift-tools-version:5.9
//
// Tact – a quiet layer for the macOS Dock, desktop and menu bar.
//
// Build the full app (Tact.app + DMG) with ./build.sh
// Open in Xcode with: open Package.swift
//
// tact-capture (Tools/TactCapture) records real videos of Tact for the website:
//   swift build -c release --product tact-capture
//

import PackageDescription

let package = Package(
    name: "Tact",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Tact", targets: ["Tact"]),
        .executable(name: "tact-capture", targets: ["TactCapture"])
    ],
    targets: [
        .executableTarget(
            name: "Tact",
            path: "Sources/Tact"
        ),
        .target(
            name: "CVirtualDisplay",
            path: "Tools/CVirtualDisplay",
            cSettings: [.unsafeFlags(["-fobjc-arc"])],
            linkerSettings: [.linkedFramework("CoreGraphics"), .linkedFramework("Foundation")]
        ),
        .executableTarget(
            name: "TactCapture",
            dependencies: ["CVirtualDisplay"],
            path: "Tools/TactCapture",
            linkerSettings: [
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreMedia")
            ]
        )
    ]
)
