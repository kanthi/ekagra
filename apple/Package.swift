// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Ekagra",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Ekagra", targets: ["Ekagra"]),
    ],
    targets: [
        // Pure logic: timer engine, settings, history maths. No AppKit, so it can be unit tested on its own.
        .target(name: "EkagraCore", path: "Sources/EkagraCore"),
        // The menu-bar app (AppKit + SwiftUI + SwiftData).
        .executableTarget(name: "Ekagra", dependencies: ["EkagraCore"], path: "Sources/Ekagra",
                          resources: [.copy("DockIcons")]),
        .testTarget(name: "EkagraCoreTests", dependencies: ["EkagraCore"], path: "Tests/EkagraCoreTests"),
        // Off-screen renders of theme components to PNG, for design review. Skipped unless
        // EKAGRA_SNAPSHOT_DIR is set. Renders views only: no app, windows, menu-bar item or saved data.
        .testTarget(name: "EkagraSnapshots", dependencies: ["Ekagra", "EkagraCore"], path: "Tests/EkagraSnapshots"),
    ],
    swiftLanguageModes: [.v5]
)
