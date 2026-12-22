// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Gizmate",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Gizmate", targets: ["Gizmate"]),
        // Loaded by /usr/bin/perl, never by Gizmate: see NowPlaying.m.
        .library(name: "GizmateNowPlaying", type: .dynamic, targets: ["GizmateNowPlaying"]),
        // The fan writer sensors.setFan installs as root once (Sources/GizmateFan).
        .executable(name: "gizmate-fan", targets: ["GizmateFan"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle.git", from: "2.7.0"),
        // The drag-into-System-Settings guide (MIT): dims the screen but the list and
        // docks Gizmate's icon beside it. Exact, because it is young and moves fast.
        .package(url: "https://github.com/fcjr/PermissionGuide.git", exact: "0.1.1"),
        // Telegram's own client library (TDLib) as an xcframework, OpenSSL inside: gizmate.telegram.
        .package(url: "https://github.com/Swiftgram/TDLibFramework.git", exact: "1.8.71-96f502d3"),
    ],
    targets: [
        // transcribe.cpp (MIT), the speech engine of the Handy app: Whisper, Parakeet and others for Dictate.
        .binaryTarget(
            name: "CTranscribe",
            url: "https://github.com/handy-computer/transcribe.cpp/releases/download/v0.6.0/TranscribeCpp.xcframework.zip",
            checksum: "f28118bb9223a5165319fff039af5ba0c8d645b55840ea9644c7d9ca88363ccd"
        ),
        .target(
            name: "GizmateNowPlaying",
            path: "Sources/GizmateNowPlaying",
            publicHeadersPath: ".",
            linkerSettings: [.linkedFramework("Foundation")]
        ),
        .executableTarget(
            name: "GizmateFan",
            path: "Sources/GizmateFan",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "Gizmate",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
                .product(name: "PermissionGuide", package: "PermissionGuide"),
                .product(name: "TDLibFramework", package: "TDLibFramework"),
                "CTranscribe"
            ],
            resources: [
                .process("Resources"),
                // Folders kept whole: every shipped gizmo has its own index.html.
                .copy("WebGizmos")
            ],
            // TDLib's objects are stamped macOS 15 and ld warns once per file, 500 lines a link.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-w"])]
        ),
        .testTarget(
            name: "GizmateTests",
            dependencies: ["Gizmate", .product(name: "TDLibFramework", package: "TDLibFramework")]
        )
    ],
    swiftLanguageModes: [.v5]
)
