// swift-tools-version: 6.0
import PackageDescription

// Single-target SwiftPM package. No live Cursor/Copilot dependencies should be
// introduced here until those providers intentionally graduate from mock data.
let package = Package(
    name: "AIUsageTracker",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "AIUsageTrackerApp",
            targets: ["AIUsageTrackerApp"]
        )
    ],
    targets: [
        .executableTarget(
            name: "AIUsageTrackerApp",
            path: "Sources/AIUsageTrackerApp",
            resources: [
                .copy("Resources")
            ],
            swiftSettings: [
                .define("AI_USAGE_TRACKER_BUNDLED_RESOURCES")
            ]
        )
    ]
)
