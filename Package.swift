// swift-tools-version: 5.7

import PackageDescription

let package = Package(
    name: "VLCKit",
    platforms: [.macOS(.v12)],
    products: [
        .library(
            name: "VLCKit",
            targets: ["VLCKitWrapper"]),
    ],
    targets: [
        // Built by build.sh from VLCKit 3.7.3 with patches/.
        .binaryTarget(
            name: "VLCKitBinary",
            url: "https://github.com/cathandnya/vlckit-macos-patched/releases/download/3.7.3-patched.2/VLCKit.xcframework.zip",
            checksum: "672e4656dc73bf290bffc7f712359856f4dc2d6ceab1133e04e73806288eacec"),
        // A binary target cannot have linker settings, so a wrapper target adds
        // the frameworks and libraries listed in the official podspec.
        .target(
            name: "VLCKitWrapper",
            dependencies: ["VLCKitBinary"],
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedLibrary("iconv"),
            ]),
    ]
)
