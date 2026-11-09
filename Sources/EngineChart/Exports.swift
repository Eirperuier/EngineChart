// Charts written in Swift as Swift Charts writes them, drawn by floo's engine (docs/chart-engine.md §10): `import
// EngineChart` and write `Chart { BarMark(x: .value("Day", day, unit: .day), y: .value("Steps", steps)) }`, its
// modifiers as Swift Charts' (`.foregroundStyle(.orange)`, `.chartXAxis { AxisMarks { … } }`), with what Swift Charts
// can't (`.joined(by:outset:cornerRadius:)`, `.blendMode(_:)`). A file that imports Swift Charts too names these as
// `EngineChart.BarMark`. What's written is the engine's writing, `ChartNode`: this module makes it, EngineChartCore
// draws it.
@_exported public import EngineChartCore
