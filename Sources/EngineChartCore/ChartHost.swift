#if canImport(UIKit) && !os(watchOS)
    public import SwiftUI
    public import UIKit

    /// A chart drawn with no SwiftUI view around it, where a caller lays out and draws views of its own (the card
    /// engine, docs/engine.md §3.12): its marks and modifiers as written (`ChartNode`, `ChartModifier`), sized as
    /// `ChartView` sizes them and drawn by the engine's view in `view`, as `EngineChartHost` draws it in SwiftUI; the
    /// marks' annotations placed for the caller to draw (`annotations`). Charts with other views of the caller's in
    /// them (a symbol's view, axis titles, a legend, what's over or behind them, a plot's style) or that scroll or are
    /// picked from are SwiftUI's still (`supported`).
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

            /// Whether a mark has a symbol drawn as views, or an annotation cut out of what's under it: its
            /// annotations are the caller's to draw (`ChartHost.annotations`).
            private static func holdsViews(_ nodes: [ChartNode]) -> Bool {
                nodes.contains { node in
                    node.modifiers.contains { $0.name == "annotationKnockout" || EngineChart.isSymbolView($0) }
                        || node.content.values.contains(where: holdsViews)
                }
            }

            /// Its size for `proposal`, as `ChartView` takes it: the room it's offered, and offered no height or all
            /// there is, no taller than reads well (`ComfortableChart`).
            /// The same for every chart, so measured on any thread (a list measures its cards side by side).
            public nonisolated static func size(width: CGFloat?, height: CGFloat?) -> CGSize {
                let width = width ?? 0
                if let height, height.isFinite { return CGSize(width: width, height: height) }
                return CGSize(width: width, height: max(ComfortableChart.most(width, rows: 0), 1))
            }
        }

        /// Draws `chart` at `size` in `environment`: the engine's view made the first time, changed after; laid out at
        /// once, so where its marks stand is known (`annotations`).
        public func update(_ chart: Chart, size: CGSize, environment: EnvironmentValues, animated: Bool = false) {
            if view.bounds.size != size { view.bounds.size = size }
            var drawn = EngineChart(marks: chart.marks, axes: ChartView.engineAxes(chart.axes, chart.marks), place: place)
            drawn.given = environment
            drawn.update(view, shown, animated: animated)
            view.layoutIfNeeded()
        }

        /// A mark's annotation, for the caller to draw what's written in it where it goes.
        public struct Annotation {
            /// The mark it's of, as written.
            public var mark: ChartNodeID
            /// The room it's offered: its mark's less its spacing all round, in a bar or a rectangle (`.overlay`); nil
            /// where it's as big as it is.
            public var offered: CGSize?
            fileprivate var annotation: EngineAnnotation
            fileprivate var frame: CGRect
            fileprivate var plot: CGRect
            fileprivate var chart: CGRect

            /// Where it goes, `size` big, in the chart's view: beside its mark as its position and alignment say,
            /// kept in the chart as Swift Charts keeps it (`EngineAnnotations.Placed`).
            public func origin(size: CGSize) -> CGPoint {
                EngineAnnotations.Placed.placed(annotation, size: size, frame: frame, plot: plot, chart: chart)
            }
        }

        /// `chart`'s annotations, each where its mark stands as last drawn, in the order they're drawn (under the
        /// later ones); none where its marks aren't laid out yet. As `EngineAnnotations` places them.
        public func annotations(_ chart: Chart) -> [Annotation] {
            guard let geometry = place.geometry else { return [] }
            let whole = CGRect(origin: .zero, size: view.bounds.size)
            let plot = CGRect(
                x: geometry.left - geometry.paddingStart,
                y: geometry.top,
                width: geometry.plot.width + geometry.paddingStart + geometry.paddingEnd,
                height: geometry.plot.height
            )
            return EngineAnnotation.of(chart.marks).compactMap { annotation in
                guard let mark = annotation.node else { return nil }
                let at = geometry.point(x: annotation.x, y: annotation.y)
                // A mark scrolled out of the plot takes its annotation with it (a rule across it stays).
                let across = if case .across = annotation.mark { true } else { false }
                guard across || (at.x >= plot.minX - 0.5 && at.x <= plot.maxX + 0.5) else { return nil }
                let frame = EngineAnnotations.frame(annotation, at: at, geometry)
                let gap = annotation.spacing ?? 4
                let offered =
                    EngineAnnotations.offersMark(annotation)
                    ? CGSize(width: max(frame.width - 2 * gap, 0), height: max(frame.height - 2 * gap, 0)) : nil
                return Annotation(mark: mark, offered: offered, annotation: annotation, frame: frame, plot: plot, chart: whole)
            }
        }
    }
#endif
