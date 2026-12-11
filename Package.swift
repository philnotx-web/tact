// swift-tools-version:5.9
//
// Tact – a quiet layer for the macOS Dock, desktop and menu bar.
//
// Build the full app (Tact.app + DMG) with ./build.sh
// Open in Xcode with: open Package.swift
//

import PackageDescription

let package = Package(
    name: "Tact",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Tact", targets: ["Tact"])
    ],
    targets: [
        .executableTarget(
            name: "Tact",
            path: "Sources/Tact"
        )
    ]
)
