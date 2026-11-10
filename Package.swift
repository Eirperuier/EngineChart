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
        .library(name: "EngineChartCore", targets: ["EngineChartCore"]),
        .library(name: "ChartEngine", targets: ["ChartEngine"]),
        .library(name: "EngineChartLab", targets: ["EngineChartLab"]),
    ],
    targets: [
        // Scales, layout, thinning and drawing, on Core Graphics alone, so it tests and measures on a Mac.
        .target(name: "ChartEngine"),
        // The chart drawn from its writing (`ChartNode`): a view of its own on iOS (`EngineChartView`), paths and words
        // anywhere (`PlotScene`, `EngineDrawing`). It doesn't import Swift Charts, so what calls it doesn't load it.
        // Apple-only: its sources compile to nothing where SwiftUI is missing.
        .target(name: "EngineChartCore", dependencies: ["ChartEngine"]),
        // What a lab times the engine with (`ChartEngineLab`, `ChartEngineScopes`, `FrameMonitor`): linked only by PageLab,
        // never in an app.
        .target(name: "EngineChartLab", dependencies: ["EngineChartCore", "ChartEngine"]),
        // Charts written in Swift as Swift Charts writes them (`Chart { BarMark(…) }.chartXAxis { … }`), drawn by the
        // engine, in SwiftUI or UIKit (`ChartUIView`). It doesn't import Swift Charts: its names are its own.
        .target(name: "EngineChart", dependencies: ["EngineChartCore"]),
        .testTarget(name: "EngineChartTests", dependencies: ["EngineChart"]),
        .testTarget(name: "ChartEngineTests", dependencies: ["ChartEngine"]),
        // Swift Charts against the engine, drawn on a Mac: `swift run -c release ChartBench`.
        .executableTarget(name: "ChartBench", dependencies: ["ChartEngine"]),
    ]
)

for target in package.targets {
    target.swiftSettings = (target.swiftSettings ?? []) + swiftSettings
}
