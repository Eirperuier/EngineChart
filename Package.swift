// swift-tools-version: 6.4

import PackageDescription

// Keep in sync across Packages/*/Package.swift (checked by Scripts/check.sh).
let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("ImmutableWeakCaptures"),
    .treatAllWarnings(as: .error),
]

/// floo's chart engine (docs/chart-engine.md): Swift Charts' marks, modifiers and axes drawn by an engine of
/// floo's own, with what Swift Charts can't (`joined`, `blendMode`, Health's looks). A package of its own, apart
/// from the cards: the cards' renderer (CardUI) is one caller of it, writing its charts in the card language; an
/// app calls it in Swift.
let package = Package(
    name: "EngineChart",
    platforms: [.iOS(.v18), .macOS(.v15), .watchOS(.v11)],
    products: [
        .library(name: "EngineChart", targets: ["EngineChart"]),
        .library(name: "ChartEngine", targets: ["ChartEngine"]),
    ],
    targets: [
        // Scales, layout, thinning and drawing, on Core Graphics alone, so it tests and measures on a Mac.
        .target(name: "ChartEngine"),
        // The chart drawn: a view of its own on iOS (`EngineChartView`), paths and words anywhere (`PlotScene`,
        // `EngineDrawing`). Apple-only: its sources compile to nothing where SwiftUI is missing.
        .target(name: "EngineChart", dependencies: ["ChartEngine"]),
        .testTarget(name: "ChartEngineTests", dependencies: ["ChartEngine"]),
        // Swift Charts against the engine, drawn on a Mac: `swift run -c release ChartBench`.
        .executableTarget(name: "ChartBench", dependencies: ["ChartEngine"]),
    ]
)

for target in package.targets {
    target.swiftSettings = (target.swiftSettings ?? []) + swiftSettings
}
