#if canImport(UIKit) && !os(watchOS)
    public import SwiftUI
    public import UIKit

    /// A chart drawn with no SwiftUI view around it, where a caller lays out and draws views of its own (the card
    /// engine, docs/engine.md §3.12): its marks and modifiers as written (`ChartNode`, `ChartModifier`), sized as
    /// `ChartView` sizes them and drawn by the engine's view in `view`, as `EngineChartHost` draws it in SwiftUI.
    /// Charts with views of the caller's in them (annotations, a symbol's view, axis titles, a legend, what's over or
    /// behind them, a plot's style) or that scroll or are picked from are SwiftUI's still (`supports`).
    @MainActor public final class ChartHost {
        /// The view it's drawn in, as large as the chart.
        public let view = UIView()
        private let shown = EngineChart.Coordinator()
        private let place = EnginePlace()

        public init() {
            view.clipsToBounds = false
        }

        /// What a chart is drawn from: its marks, its axes and the colors of the text where it reads.
        @MainActor public struct Chart {
            var marks: [ChartNode]
            var axes: ChartAxes

            /// `content` as written in `Chart { … }`, under `modifiers` (as written on it, nearest first), its marks and
            /// axes in `ink` (the text's levels where it reads on a background or a field; nil on the plain panel).
            public init(content: [ChartNode], modifiers: [ChartModifier], ink: [Color]?) {
                marks = ChartMarkFacts.drawn(content)
                var axes = ChartTables.axes(modifiers)
                axes.ink = ink
                self.axes = axes
            }

            /// Whether it's drawn here: marks and axes only, nothing of the caller's views, nothing picked or scrolled.
            public var supported: Bool {
                if EnginePie.holds(marks) { return false }
                if axes.legend != .hidden {
                    if EngineShades(marks, axes: axes) != nil { return false }
                    if !EngineLegend(marks, axes: axes).entries.isEmpty || axes.legendContent != nil { return false }
                }
                if !axes.overlays.isEmpty || axes.plotStyle != nil || !axes.axisStyles.isEmpty { return false }
                if axes.xTitle != nil || axes.yTitle != nil { return false }
                if axes.xSelection != nil || axes.ySelection != nil || axes.angleSelection != nil { return false }
                if axes.xRangeSelection != nil || axes.yRangeSelection != nil { return false }
                if axes.scroll != nil || axes.xPosition != nil || axes.yPosition != nil { return false }
                if ChartView.categories(marks, "x") > 0 || ChartView.categories(marks, "y") > 0 { return false }
                return !Self.holdsViews(marks)
            }

            /// Whether a mark has an annotation or a symbol drawn as views.
            private static func holdsViews(_ nodes: [ChartNode]) -> Bool {
                nodes.contains { node in
                    node.modifiers.contains { $0.name == "annotation" || EngineChart.isSymbolView($0) }
                        || node.content.values.contains(where: holdsViews)
                }
            }

            /// Its size for `proposal`, as `ChartView` takes it: the room it's offered, and offered no height or all
            /// there is, no taller than reads well (`ComfortableChart`).
            public func size(width: CGFloat?, height: CGFloat?) -> CGSize {
                let width = width ?? 0
                if let height, height.isFinite { return CGSize(width: width, height: height) }
                return CGSize(width: width, height: max(ComfortableChart(rows: 0).most(width), 1))
            }
        }

        /// Draws `chart` at `size` in `environment`: the engine's view made the first time, changed after.
        public func update(_ chart: Chart, size: CGSize, environment: EnvironmentValues, animated: Bool = false) {
            if view.bounds.size != size { view.bounds.size = size }
            var drawn = EngineChart(marks: chart.marks, axes: ChartView.engineAxes(chart.axes, chart.marks), place: place)
            drawn.given = environment
            drawn.update(view, shown, animated: animated)
        }
    }
#endif
