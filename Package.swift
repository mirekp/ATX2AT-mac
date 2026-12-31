// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ATX2AT",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ATX2AT", targets: ["ATX2AT"]),
        // Not "atx2at": on a case-insensitive disk that is the same file as the app's binary.
        // The Makefile renames it.
        .executable(name: "atx2at-cli", targets: ["ATX2ATCLI"]),
    ],
    targets: [
        .target(name: "ATX2ATCore"),
        .executableTarget(name: "ATX2AT", dependencies: ["ATX2ATCore"]),
        .executableTarget(name: "ATX2ATCLI", dependencies: ["ATX2ATCore"]),
        .testTarget(name: "ATX2ATCoreTests", dependencies: ["ATX2ATCore"]),
        .testTarget(name: "ATX2ATTests", dependencies: ["ATX2AT", "ATX2ATCLI", "ATX2ATCore"]),
    ]
)
