#if canImport(SwiftUI)
    import ChartEngine
    import CoreGraphics
    import SwiftUI

    /// A kind of mark of a series, as the card wrote them: how it's drawn, its color and name, its
    /// values, and what bars and areas stand on (stacked, a range) where not on 0.
    struct ChartSeries {
        typealias Mark = PlotLayer.Kind

        var mark: Mark
        var color: ChartColor
        var name = ""
        var top: SeriesColumns
        var base: SeriesColumns?
        /// What each point is, where it isn't its top: a stacked bar's own value.
        var values: [Double]?
        /// How its bars, lines and points are drawn.
        var look = PlotLayer.Look()
        /// Its lines' `lineStyle`, where the card gave one: width, cap, dashes.
        var stroke: Stroke?
        /// `shadow` and `blur`, as SwiftUI draws them.
        var shadow: Shadow?
        var blur: Double?
        /// The card's layer it draws (a line and its points both its), and, in a `mask { … }`, the layer it
        /// shows: drawn only as that one's mask.
        var source = 0
        var maskOf: Int?
        /// A style that isn't a color: drawn over each mark's frame, or the plot's.
        var fill: Fill?

        struct Fill {
            var image: CGImage?
            var opacity: Double
            var alignsWithPlot: Bool
            /// The style as written, for SwiftUI to paint itself where the view's layers aren't (`EngineDrawing`).
            var style: ChartValue?
            /// A linear gradient's colors and its ends, shares of the frame: drawn on past its ends in
            /// their colors, as SwiftUI draws it, over a line's stroke too.
            var linear: Linear?

            struct Linear {
                var gradient: CGGradient
                var start: CGPoint
                var end: CGPoint
            }
        }

        struct Shadow: Equatable {
            var color: ChartColor
            var radius: Double
            var x: Double
            var y: Double
        }

        struct Stroke {
            var width: Double
            var cap: CGLineCap
            var dash: [NSNumber]?
        }
    }

    /// Where its marks stand on screen now, for what a card puts over them (`annotation`): x from
    /// `start` at `pitch` points a second, scrolled `offset` along; y on the scale over the plot's height.
    struct PlotGeometry: Equatable {
        var start: Double
        var pitch: Double
        var offset: Double
        var low: Double
        var high: Double
        var plot: CGSize
        /// Where the plot starts across the chart.
        var left = 0.0
        /// How y's values are warped along it, and x's.
        var warp: ScaleWarp?
        var xWarp: ScaleWarp?
        /// How far along x a value's drawn from where it reads: half a bar's slot where x is fitted to its bars,
        /// as Swift Charts draws a bar at its date (`fitsEnds`).
        var shift = 0.0
        /// Where the plot starts down the chart.
        var top = 0.0
        /// The room `chartXScale(range: .plotDimension(…))` leaves at the plot's start and end, outside `plot` but
        /// in the plot as Swift Charts frames it: a rule across the plot runs through it.
        var paddingStart = 0.0
        var paddingEnd = 0.0
        /// The room at the top of each row down y kept for its name (`PlotLayer.Kind.rows(label:)`), its bar under it.
        var rowLabel = 0.0

        /// The point a value stands at, in the chart's own space; with no y, the plot's top.
        func point(x: Double, y: Double?) -> CGPoint {
            CGPoint(
                x: left + ((xWarp?.apply(x) ?? x) - start) * pitch - offset,
                y: top + (y.map { plot.height - ((warp?.apply($0) ?? $0) - low) / (high - low) * plot.height } ?? 0)
            )
        }
    }

    /// What the card said VoiceOver says of a mark.
    struct ChartSpeech: Equatable {
        var label: String?
        var value: String?
        var hidden = false
    }

    extension PlotLayer.Kind {
        /// Whether its marks are lines a `lineStyle` sets: lines and rules.
        var filled: Bool { !strokedLines }

        var strokedLines: Bool {
            switch self {
            case .line, .levels, .marks, .spans, .curve: true
            case .bars, .area, .points, .rects, .rows, .band: false
            }
        }
    }
#endif
