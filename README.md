# EngineChart

Charts written the way Swift Charts writes them, drawn by an engine of their own.

```swift
import EngineChart

Chart(weeks) { week in
    BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Tasks", week.tasks))
}
.chartXAxis { AxisMarks(values: .stride(by: .month)) }
```

The marks, modifiers and axes have Swift Charts' names, but nothing here imports Swift Charts. Marks and axes are drawn by the engine's own layers with Core Graphics. It also covers some things Swift Charts can't do: joined marks, blend modes, and the looks of the Health app's charts.

In UIKit, a chart goes in a `ChartUIView`:

```swift
let view = ChartUIView(Chart { … })
```

## Libraries

| Product | What it is |
| --- | --- |
| `EngineChart` | Charts written in Swift (`Chart { BarMark(…) }`), in SwiftUI or UIKit (`ChartUIView`). |
| `EngineChartCore` | A chart drawn from a description as data (`ChartNode`): its view (`EngineChartView`) and its paths and words (`PlotScene`). |
| `ChartEngine` | Scales, layout, thinning and drawing, on Core Graphics alone. |
| `EngineChartLab` | What a lab app times the engine with (`ChartEngineLab`, `ChartEngineScopes`, `FrameMonitor`); not for shipping apps. |

`swift run -c release ChartBench` compares the engine with Swift Charts on a Mac.

## Requirements

- Swift 6.4 or later.
- iOS 18, macOS 15, or watchOS 11.

## Installation

```swift
.package(url: "https://github.com/Eirperuier/EngineChart.git", from: "0.1.0")
```

## License

MIT
