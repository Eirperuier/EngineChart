#if canImport(SwiftUI)
    import ChartEngine
    import SwiftUI
    #if !os(watchOS)
        import QuartzCore
    #endif
    #if canImport(UIKit)
        import UIKit
    #endif

    /// What an engine chart draws, worked out from what it holds and its size alone: where its plot stands, its scale,
    /// its axes' lines and words, its marks' paths and how they're drawn. `EngineChartView` draws it in layers and
    /// moves it as it scrolls and rescales; a chart drawn without its view (`EngineDrawing`) draws the same from it.
    @MainActor struct PlotScene {
        var layers: [ChartSeries]
        /// The layers thinned for drawing.
        var plots: [PlotLayer]
        var xAxes: [EngineAxis]
        var yAxes: [EngineAxis]
        /// The chart's size.
        var bounds: CGSize
        /// How far x reaches and how much of it shows at once.
        var start: Double
        var end: Double
        var visible: Double
        /// y's scale as drawn, and as it was before its padding (`padded`).
        var scale: (low: Double, high: Double)
        var core: (low: Double, high: Double)
        /// How wide y's values are given.
        var scaleWidth: Double
        /// Whether the axes write values; how much more x's marks take than Swift Charts' own.
        var xLabeled = true
        var yLabeled = true
        var axisDrop = 0.0
        var xPadding = (0.0, 0.0)
        var yPadding = (0.0, 0.0)
        var xWarp: ScaleWarp?
        var yWarp: ScaleWarp?
        var yDomain: ClosedRange<Double>?
        var includesZero = false
        /// How much of y shows at once, scrolling along it; nil, all of it.
        var yWindow: Double?
        var fitsEnds = false
        var centersBars = false
        var keepsLastLabel = false
        var unclipped = false
        var traits: ChartTraits
        /// Whether y's scale is set yet: until it is, no marks are drawn, and none of y's.
        var scaled = false
        /// Laid out without a view (`laidOut`): where x opens and y opens, how far down y shows from its top, and how far
        /// along x it's scrolled, in points.
        var opening: Double?
        var yOpening: Double?
        var yShift = 0.0
        var offset = 0.0

        /// What a chart's made with: its layers, how far x reaches over them, how much of it shows at once and where it
        /// opens, its axes and scales.
        @MainActor struct Setup {
            var layers: [ChartSeries] = []
            var extent = (0.0, 0.0)
            var visible: Double
            var opening: Double?
            var yDomain: ClosedRange<Double>?
            var yWindow: Double?
            var yOpening: Double?
            var yWarp: ScaleWarp?
            var xWarp: ScaleWarp?
            var xPadding = (0.0, 0.0)
            var yPadding = (0.0, 0.0)
            /// Swift Charts' own axes unless the card's are set.
            var xAxes: [EngineAxis]
            var yAxes: [EngineAxis]
            var includesZero = false
            var scrollTarget: ChartScrollTarget?
            var centersBars = false
            var fitsEnds = false
            var keepsLastLabel = false
            var unclipped = false

            init(visible: Double) {
                self.visible = visible
                xAxes = [EngineAxis(values: .automatic(desiredCount: nil), dates: true, x: true, visible: visible)]
                yAxes = [EngineAxis(values: .automatic(desiredCount: nil), dates: false, x: false, visible: visible)]
            }
        }

        init(
            layers: [ChartSeries],
            plots: [PlotLayer],
            xAxes: [EngineAxis],
            yAxes: [EngineAxis],
            bounds: CGSize,
            start: Double,
            end: Double,
            visible: Double,
            scale: (low: Double, high: Double),
            core: (low: Double, high: Double),
            scaleWidth: Double,
            traits: ChartTraits
        ) {
            (self.layers, self.plots, self.xAxes, self.yAxes) = (layers, plots, xAxes, yAxes)
            (self.bounds, self.start, self.end, self.visible) = (bounds, start, end, visible)
            (self.scale, self.core, self.scaleWidth, self.traits) = (scale, core, scaleWidth, traits)
        }

        /// The chart `setup` makes laid out `size` big, as its view lays it out where it can't be shown
        /// (`EngineChart.picture`): x reaching over its layers, y's scale set for them before it has a size, then laid
        /// out at it, again where y's values then take more room, scrolled to where it opens.
        static func laidOut(_ setup: Setup, size: CGSize, traits: ChartTraits) -> PlotScene {
            var scene = PlotScene(
                layers: setup.layers,
                plots: Self.thinned(setup.layers),
                xAxes: setup.xAxes,
                yAxes: setup.yAxes,
                bounds: .zero,
                start: 0,
                end: 0,
                visible: setup.visible,
                scale: (0, 1),
                core: (0, 1),
                scaleWidth: 0,
                traits: traits
            )
            (scene.xPadding, scene.yPadding, scene.xWarp, scene.yWarp) = (
                setup.xPadding, setup.yPadding, setup.xWarp, setup.yWarp
            )
            (scene.yDomain, scene.includesZero, scene.yWindow) = (setup.yDomain, setup.includesZero, setup.yWindow)
            (scene.fitsEnds, scene.centersBars) = (setup.fitsEnds, setup.centersBars)
            (scene.keepsLastLabel, scene.unclipped) = (setup.keepsLastLabel, setup.unclipped)
            (scene.opening, scene.yOpening) = (setup.opening, setup.yOpening)
            // x over its layers (`EngineChartView.reach`): centered, from the first bar's middle to the last's.
            var extent = setup.extent
            if scene.centersBars, !scene.fitsEnds,
                let layer = scene.layers.first(where: { if case .bars = $0.mark { true } else { false } }),
                case .bars(let slot) = layer.mark, extent.1 - extent.0 > slot
            {
                extent = (extent.0 + slot / 2, extent.1 - slot / 2)
            }
            (scene.start, scene.end) = extent
            _ = scene.setScale()
            scene.bounds = size
            // Laid out (`EngineChartView.layoutSubviews`), and again while y's values widen.
            var content = 0.0
            var keeping: Double?
            for _ in 0..<3 {
                if let fit = scene.fittedEnds {
                    (scene.start, scene.end, scene.visible) = (fit.0, fit.1, fit.1 - fit.0)
                }
                (scene.axisDrop, scene.xLabeled, scene.yLabeled) = scene.fitted
                let atEnd = content == 0
                content = (scene.end - scene.start) * scene.pitch
                if atEnd {
                    let last = max(content - scene.plotSize.width, 0)
                    scene.offset =
                        scene.opening.map { min(max(($0 + scene.shift - scene.start) * scene.pitch, 0), last) } ?? 0
                } else if let keeping {
                    scene.offset = max((keeping - scene.start) * scene.pitch, 0)
                }
                let shown = scene.start + scene.offset / scene.pitch
                guard scene.setScale() else { break }
                keeping = shown
            }
            return scene
        }

        /// Sets y's scale for what's shown, as the view does once something is (`EngineChartView.setScale`): cut to the
        /// window that shows, widened by its padding; and the room its values take. Whether that room grew.
        mutating func setScale() -> Bool {
            guard shownExtent != nil || yDomain != nil && plots.allSatisfy(\.look.yInPlot) else { return false }
            let whole = targetScale
            var cut = whole
            if let yWindow, whole.high - whole.low > yWindow {
                if let top = yOpening { (yShift, yOpening) = (whole.high - top, nil) }
                if let windowed = windowed(whole, shift: yShift) { (cut, yShift) = windowed }
            }
            core = cut
            scale = padded(cut)
            scaled = true
            // Swift Charts' labels stand 4 points off the plot.
            let widest = yTicks().map { $0.label.map { Self.labelSize($0).width } ?? 0 }.max() ?? 0
            guard besideAxis != nil, widest + 4 > scaleWidth else { return false }
            scaleWidth = (widest + 4).rounded(.up)
            return true
        }

        // MARK: Where the plot stands

        /// x's height under the plot: Swift Charts' own, and as much again as its labels stand further off.
        var axisHeight: Double {
            // Inside the plot, or writing no values, none.
            xAxes.allSatisfy(\.inPlot) || !xLabeled ? 0 : Self.axisHeight + axisDrop
        }

        /// Where the marks are drawn: the plot inside its x padding.
        var plotSize: CGSize {
            CGSize(
                width: max(plotWidth - xPadding.0 - xPadding.1, 1),
                height: max(bounds.height - (xAxes.isEmpty ? 0 : axisHeight), 1)
            )
        }

        /// Where the plot starts down the chart: under x's marks where they stand over it (`position: .top`).
        var plotTop: Double { xAxes.contains(where: \.top) ? axisHeight : 0 }

        /// The plot's width, its lines across it.
        var plotWidth: Double {
            max(bounds.width - (yLabeled && besideAxis != nil ? scaleWidth : 0), 1)
        }

        /// Points along x for one second of it.
        var pitch: Double { plotSize.width / visible }

        /// Where the plot starts across the chart: after the y axis's values where they're on the leading side
        /// (`AxisMarks(position: .leading)`), else at its edge.
        var plotX: Double { yLabeled && besideAxis?.leading == true ? scaleWidth : 0 }

        /// The slot of the bars x is fitted to (`fitsEnds`) or centered on (`centersBars`).
        var fittedSlot: Double? {
            guard fitsEnds || centersBars,
                let layer = layers.first(where: { if case .bars = $0.mark { $0.top.count > 0 } else { false } }),
                case .bars(let slot) = layer.mark
            else { return nil }
            return slot
        }

        /// How far along a value's drawn from where it reads: half a bar's slot where bars stand centered.
        var shift: Double { fittedSlot.map { $0 / 2 } ?? 0 }

        /// Where x reaches for `fitsEnds`, as Swift Charts' does for bars a unit long (iOS 27, measured): from the
        /// first bar's middle to the last's, the end bars half out past the plot's edges; a single bar its slot.
        var fittedEnds: (Double, Double)? {
            guard fitsEnds,
                let layer = layers.first(where: { if case .bars = $0.mark { $0.top.count > 0 } else { false } }),
                case .bars(let slot) = layer.mark, let first = layer.top.x.first, let last = layer.top.x.last
            else { return nil }
            return last > first ? (first + slot / 2, last + slot / 2) : (first, first + slot)
        }

        /// How much more x's marks take than Swift Charts' own, and whether each axis writes values, for what shows from
        /// x's start.
        var fitted: (drop: Double, xLabeled: Bool, yLabeled: Bool) {
            let drop =
                xAxes.map { $0.drop(over: xWarp == nil ? $0.values(start, start + visible, anchor: start) : []) }.max()
                ?? 0
            return (
                drop, xAxes.contains { $0.writesLabels(at: start) }, yAxes.contains { $0.writesLabels(at: scale.low) }
            )
        }

        func frame(of tile: Int) -> TileFrame {
            let from = start + Double(tile) * visible
            return TileFrame(
                start: from,
                end: from + visible,
                low: scale.low,
                high: scale.high,
                size: plotSize,
                scale: traits.scale
            )
        }

        /// A layer's marks in a tile, in the tile's plot; none until y's scale is set.
        func path(of tile: Int, layer: Int) -> CGPath? {
            guard scaled, layer < plots.count else { return nil }
            let path = plots[layer].path(in: frame(of: tile))
            // A level runs the plot's whole width, the room `chartXScale(range: .plotDimension(…))` leaves at its ends
            // too, as Swift Charts draws a `RuleMark(y:)` (iOS 27, measured); the tiles lie between that room.
            guard case .levels = plots[layer].kind, xPadding != (0, 0) else { return path }
            let first = tile == 0
            let last = Double(tile + 1) * visible >= end - start - (end - start) * 1e-9
            guard first || last else { return path }
            let widened = CGMutablePath()
            path.applyWithBlock { element in
                let point = element.pointee.points[0]
                switch element.pointee.type {
                case .moveToPoint: widened.move(to: CGPoint(x: first && point.x <= 0 ? -xPadding.0 : point.x, y: point.y))
                case .addLineToPoint:
                    widened.addLine(
                        to: CGPoint(x: last && point.x >= plotSize.width - 1e-6 ? point.x + xPadding.1 : point.x, y: point.y)
                    )
                default: break
                }
            }
            return widened
        }

        /// The tiles drawn scrolled `offset` along: the one showing and one either side, those x reaches.
        func tiles(at offset: Double) -> [Int] {
            let first = Int(floor(offset / plotSize.width)) - 1
            return (first...(first + 2)).filter { $0 >= 0 && Double($0) * visible < end - start }
        }

        /// Where the marks stand, scrolled `offset` points along x.
        func geometry(offset: Double) -> PlotGeometry {
            PlotGeometry(
                start: start,
                pitch: pitch,
                offset: offset,
                low: scale.low,
                high: scale.high,
                plot: plotSize,
                left: plotX + xPadding.0,
                warp: yWarp,
                xWarp: xWarp,
                shift: shift,
                top: plotTop,
                paddingStart: xPadding.0,
                paddingEnd: xPadding.1,
                rowLabel: layers.lazy.compactMap { if case .rows(let label) = $0.mark { label } else { nil } }.first ?? 0
            )
        }

        // MARK: y's scale

        /// The lowest and highest of what's shown, of all the layers: bars and areas with what they stand on, levels
        /// wherever they are. Nil while nothing is.
        var shownExtent: (low: Double, high: Double)? {
            // A point on the right edge is shown too: a chart that doesn't scroll ends on its last.
            let all = plots.compactMap { $0.extent(from: start, to: end.nextUp) }
            guard let low = all.map(\.low).min(), let high = all.map(\.high).max() else { return nil }
            return (low, high)
        }

        /// The scale for what's shown, as the card sets it (`chartYScale(domain:)`), else over everything, rounded
        /// out to y's values as Swift Charts' is; `scale` while nothing's shown.
        var targetScale: (low: Double, high: Double) {
            if let yDomain, let yWarp { return (yWarp.apply(yDomain.lowerBound), yWarp.apply(yDomain.upperBound)) }
            if let yDomain { return (yDomain.lowerBound, yDomain.upperBound) }
            guard var (low, high) = shownExtent else { return scale }
            if let yWarp {
                // Rounded among the values themselves, then warped.
                var (from, to) = (yWarp.invert(low), yWarp.invert(high))
                if includesZero, yWarp != .log { (from, to) = (min(from, 0), max(to, 0)) }
                let count: Int? = if case .automatic(let count)? = yAxes.first?.values { count } else { nil }
                let (bottom, top) = yWarp.rounded(from, to) { low, high in
                    let step = AxisTicks.roundedStep(low, high, count: count)
                    let bottom = (low / step).rounded(.down) * step
                    return (bottom, max((high / step).rounded(.up) * step, bottom + step))
                }
                return (yWarp.apply(bottom), max(yWarp.apply(top), yWarp.apply(bottom) + .ulpOfOne))
            }
            if includesZero { (low, high) = (min(low, 0), max(high, 0)) }
            // Without a y axis, just what's shown, as Swift Charts' (iOS 27, measured: 0 to 5, not 6, with
            // `chartYAxis(.hidden)`); and where its axes write their values (listed, or a stride), what's shown and
            // those values (iOS 27, measured: marks to 6.3 with `values: [0, 2, 4]` reach 6.3).
            guard !yAxes.isEmpty else { return (low, max(high, low + .ulpOfOne)) }
            let written = yAxes.allSatisfy { if case .automatic = $0.values { false } else { true } }
            let listed: [Double] = yAxes.flatMap { axis -> [Double] in
                if case .listed(let values) = axis.values { values } else { [] }
            }
            if written { return (min(low, listed.min() ?? low), max(high, listed.max() ?? high, low + .ulpOfOne)) }
            // Rounded out to the y axis's values, about as many as it asks for.
            let count: Int? = if case .automatic(let count)? = yAxes.first?.values { count } else { nil }
            let step = AxisTicks.roundedStep(low, high, count: count)
            let bottom = (low / step).rounded(.down) * step
            let top = max((high / step).rounded(.up) * step, bottom + step)
            // Values listed for the axis widen it to them, not rounded (iOS 27, measured: [0, 4.5] over marks to 4
            // reaches 4.5; [0, 1500, 3000] over marks to 2,000 reaches 3,000).
            return (min(bottom, listed.min() ?? bottom), max(top, listed.max() ?? top))
        }

        /// `scale` widened by `yPadding`'s points at each end.
        func padded(_ scale: (low: Double, high: Double)) -> (low: Double, high: Double) {
            let room = plotSize.height - yPadding.0 - yPadding.1
            guard yPadding != (0, 0), room > 0, scale.high > scale.low else { return scale }
            let perPoint = (scale.high - scale.low) / room
            return (scale.low - yPadding.0 * perPoint, scale.high + yPadding.1 * perPoint)
        }

        /// `whole` cut to the window that shows, `shift` down from its top (kept inside it); and that shift.
        func windowed(
            _ whole: (low: Double, high: Double),
            shift: Double
        ) -> (scale: (low: Double, high: Double), shift: Double)? {
            guard let yWindow, whole.high - whole.low > yWindow else { return nil }
            let shift = min(max(shift, 0), whole.high - whole.low - yWindow)
            return ((whole.high - shift - yWindow, whole.high - shift), shift)
        }

        // MARK: x's marks

        /// An axis's words where they stand: their frame across (cut to `cut` wide where they're cut short), and,
        /// turned, how and where their middle then stands.
        struct Words {
            var label: EngineAxis.Label
            var frame: CGRect
            var turned: (angle: Double, position: CGPoint)?
            var cut = false
        }

        /// x's marks in a tile: its lines, each stroke its path, and its words, in the tile's own space.
        struct Marks {
            var strokes: [(line: EngineAxis.Line, path: CGPath)] = []
            var words: [Words] = []
        }

        /// How much of the step to the next value a label cut short to it leaves (iOS 27, measured).
        static let labelRoom = 5.0

        /// A label's frame with its `anchor` point at `point`, as wide as its words and a point.
        static func frame(_ label: EngineAxis.Label, at point: CGPoint, anchor: UnitPoint) -> CGRect {
            let size = (label.text as NSString).size(withAttributes: [.font: label.font])
            let width = ceil(size.width) + 1
            let height = ceil(label.font.lineHeight)
            // Anchored by the text's own width, the frame's slack past it.
            return CGRect(
                x: point.x - anchor.x * size.width,
                y: point.y - anchor.y * height,
                width: width,
                height: height
            )
        }

        func xMarks(tile index: Int) -> Marks {
            let width = plotSize.width
            let height = plotSize.height
            let tileStart = start + Double(index) * visible
            var marks = Marks()
            var paths: [CGMutablePath] = []
            func strokePath(_ line: EngineAxis.Line) -> CGMutablePath {
                if let known = marks.strokes.firstIndex(where: { $0.line == line }) { return paths[known] }
                let path = CGMutablePath()
                marks.strokes.append((line, path))
                paths.append(path)
                return path
            }
            // Fitted to its bars, a unit's marks stand at its bar's middle, as Swift Charts' do.
            let shift = self.shift
            for axis in xAxes {
                /// The labels that would be drawn, each where it'd stand, before those that run into others are left out
                /// (`kept`): its words, its text's start and end, how far apart from others it must stand, its priority.
                var candidates: [(words: Words, start: Double, end: Double, apart: Double?, priority: Double)] = []
                // Fitted, the last bar's mark stands on the plot's end, and is drawn there.
                let past =
                    fitsEnds && index == Int(((end - start) / visible).rounded(.up)) - 1 ? (end - start) * 1e-6 : 0
                // Where each value stands and the value: on a warped scale, chosen among the values themselves and set
                // where they warp to.
                let (from, to) = (tileStart - shift, tileStart + visible - shift + past)
                let values: [(at: Double, value: Double)]
                if let xWarp {
                    // Chosen over the tile without the end's hair, which warping back would widen.
                    let (low, high) = (xWarp.invert(from), xWarp.invert(tileStart + visible - shift))
                    values = (xWarp.values(low, high) ?? axis.values(low, high))
                        .map { (xWarp.apply($0), $0) }.filter { $0.at >= from - 1e-9 && $0.at <= to + 1e-9 }
                } else {
                    // The value at a tile's end is the next tile's to draw, else drawn twice; the last tile's end is its
                    // own.
                    let endsHere = tileStart + visible >= end - (end - start) * 1e-9
                    values = axis.values(from, to, anchor: start - shift)
                        .filter { endsHere || past > 0 || $0 < to - (to - from) * 1e-9 }.map { ($0, $0) }
                }
                // Over the plot, its ticks go up from the plot's top and its labels stand over them; inside it, over its
                // bottom or under its top.
                let over = axis.top != axis.inPlot
                let (top, edge, down) = (plotTop, axis.top ? plotTop : plotTop + height, over ? -1.0 : 1.0)
                let aligned = axis.preset == .aligned
                for (number, (at, value)) in values.enumerated() {
                    let x = (at + shift - tileStart) * pitch
                    for part in axis.parts(at: value, index: number, count: values.count) {
                        switch part {
                        case .grid(let line):
                            strokePath(line).move(to: CGPoint(x: x, y: top))
                            strokePath(line).addLine(to: CGPoint(x: x, y: top + height))
                        case .tick(let line, let length):
                            strokePath(line).move(to: CGPoint(x: x, y: edge))
                            strokePath(line).addLine(to: CGPoint(x: x, y: edge + down * (length ?? 0)))
                        case .label(let label):
                            // Centered in the step to the next value, or the one before's length at the last.
                            let step =
                                number + 1 < values.count
                                ? values[number + 1].at - at : (number > 0 ? at - values[number - 1].at : 0)
                            // On a log scale the value at x's end is labeled, before its line (iOS 27, measured).
                            let last = at + shift >= end - (end - start) * 1e-6
                            let before = xWarp == .log && last && label.anchor == nil && !label.centered
                            let along = label.centered ? x + step * pitch / 2 : x
                            let anchor =
                                label.anchor
                                ?? (over
                                    ? (label.centered || aligned ? .bottom : before ? .bottomTrailing : .bottomLeading)
                                    : (label.centered || aligned ? .top : before ? .topTrailing : .topLeading))
                            // Swift Charts sets a label 4 points off its value (`horizontalSpacing`, `verticalSpacing`),
                            // away from the point it's anchored by (iOS 27, measured).
                            let away = { (spacing: Double?, side: Double) in
                                (spacing ?? 4) * (side < 0.5 ? 1 : side > 0.5 ? -1 : 0)
                            }
                            let point = CGPoint(
                                x: along + away(label.spacing.x, anchor.x),
                                y: edge + away(label.spacing.y, anchor.y)
                            )
                            var words = Words(label: label, frame: Self.frame(label, at: point, anchor: anchor))
                            // Turned, its frame stands where it would across: off its value and under the plot, reading
                            // down from there, or up to there (iOS 27, measured).
                            if label.turned != 0 {
                                let (origin, size) = (words.frame.origin, words.frame.size)
                                // Its line's top toward the plot's end reading down, its start reading up. Its text's
                                // end, not its frame's, under the plot reading up.
                                let across =
                                    label.turned > 0 ? label.font.lineHeight - size.height / 2 : size.height / 2
                                let down = label.turned > 0 ? size.width / 2 : label.extent - size.width / 2
                                let position = CGPoint(x: origin.x + across, y: origin.y + down)
                                words.turned = (Double(label.turned) * .pi / 2, position)
                            }
                            // Aligned (`preset: .aligned`), not scrolling, one past the chart's edge is moved back in, its
                            // text's end at the edge, the first's start at the chart's start, as Swift Charts aligns them.
                            if aligned, fitsEnds || unclipped, label.turned == 0 {
                                let ink = (label.text as NSString).size(withAttributes: [.font: label.font]).width
                                let right = bounds.width - plotX - xPadding.0 - Double(index) * width
                                let left = -plotX - Double(index) * width
                                let end = words.frame.minX + min(ink, words.frame.width)
                                if end > right {
                                    words.frame.origin.x -= end - right
                                } else if words.frame.minX < left {
                                    words.frame.origin.x += left - words.frame.minX
                                }
                            }
                            // What it covers, turned or not.
                            var covered = words.frame
                            if let turned = words.turned {
                                covered = CGRect(
                                    x: turned.position.x - words.frame.height / 2,
                                    y: turned.position.y - words.frame.width / 2,
                                    width: words.frame.height,
                                    height: words.frame.width
                                )
                            }
                            // Swift Charts' own cut short to the step to the next value, less their spacing.
                            if label.fits, label.turned == 0, anchor.x == 0, xWarp == nil, step > 0 {
                                let room = max(step * pitch - Self.labelRoom, 0)
                                if words.frame.width - 1 > room {
                                    words.cut = true
                                    words.frame.size.width = room
                                    covered = words.frame
                                }
                            }
                            // Its text's end, not its frame's, the next stands apart from (iOS 27, measured: S M T W T F
                            // in days 15 points apart, all written).
                            let ink = (label.text as NSString).size(withAttributes: [.font: label.font]).width
                            // Not scrolling, one that would run past the chart's edge is left out, as Swift Charts leaves
                            // it, its text's end (not its frame's slack; cut short, the cut's) past it. Swift Charts' own run on past the edge,
                            // at a unit one by one; a card's are left out.
                            let reaches = label.turned == 0 ? min(covered.minX + ink, covered.maxX) : covered.maxX
                            if fitsEnds || unclipped, !(keepsLastLabel && label.fits), !aligned,
                                Double(index) * width + reaches > bounds.width - plotX - xPadding.0 + 0.5
                            {
                                continue
                            }
                            // Nor one anchored by its end that would run back past the chart's start, as the first
                            // value's does (iOS 27, measured: `anchor: .topTrailing` leaves the first label out).
                            if fitsEnds || unclipped, !aligned, anchor.x > 0.5,
                                covered.minX < -plotX - Double(index) * width - 0.5
                            {
                                continue
                            }
                            // Nor, on numbers, the one at x's end, though its line is drawn: its text's middle would be
                            // past the plot, past the room `chartXScale(range:)` leaves there where it leaves too little
                            // (iOS 27, measured: "10" 10 points from the end left out, 11 to 30 labeled). Anchored by its
                            // end (`anchor: .topTrailing`), its text runs back from its value and is kept, as Swift Charts
                            // keeps it.
                            if fitsEnds || unclipped, fittedSlot == nil, !before, !aligned, last,
                                away(label.spacing.x, anchor.x) + ink * (0.5 - anchor.x) > xPadding.1
                            {
                                continue
                            }
                            candidates.append(
                                (words, covered.minX, label.turned == 0 ? covered.minX + ink : covered.maxX, label.apart, label.priority)
                            )
                        }
                    }
                }
                marks.words += Self.kept(candidates)
            }
            return marks
        }

        /// The labels an axis draws of those that would be (`candidates`, in the order along it): one that runs into a
        /// label kept before it is left out, as Swift Charts' greedy resolution leaves it, 4 points apart unless the card
        /// says; those of higher `priority` (`.greedy(priority:)`) kept first, those of the same in order along the axis.
        static func kept(
            _ candidates: [(words: Words, start: Double, end: Double, apart: Double?, priority: Double)]
        ) -> [Words] {
            var spans: [(start: Double, end: Double)] = []
            var keep = Array(repeating: false, count: candidates.count)
            let order = candidates.indices.sorted { (-candidates[$0].priority, $0) < (-candidates[$1].priority, $1) }
            for index in order {
                let label = candidates[index]
                if let apart = label.apart,
                    spans.contains(where: { label.start < $0.end + apart && $0.start < label.end + apart })
                {
                    continue
                }
                keep[index] = true
                spans.append((label.start, label.end))
            }
            return candidates.indices.filter { keep[$0] }.map { candidates[$0].words }
        }

        // MARK: How marks are drawn

        /// How a layer's marks are drawn: as a shape layer draws them, or, see-through or styled with what isn't a color,
        /// as a marks layer does (`MarksLayer`), with a shadow or blurred.
        struct Style {
            var fill: CGColor?
            var stroke: CGColor?
            var lineWidth: CGFloat = 1
            var cap = CGLineCap.butt
            var join = CGLineJoin.miter
            var dash: [NSNumber]?
            /// See-through: each mark filled over the others (`MarksLayer.fill`).
            var seeThrough: CGColor?
            /// A style laid over each mark (`MarksLayer.texture`), a line's run stroked as drawn.
            var texture: ChartSeries.Fill?
            var stroked = false
            var shadow: (color: CGColor, opacity: Float, radius: CGFloat, offset: CGSize)?
            /// Blurred: only its shadow, its outline the marks' (`MarksLayer.blurred`).
            var blurred: Double?
            /// Drawn as a marks layer draws.
            var drawsItself = false
            /// Its marks one shape (`MarksLayer.whole`).
            var whole = false

            #if !os(watchOS)
                /// Its marks' layer styled so.
                func apply(to marks: CAShapeLayer) {
                    (marks.fillColor, marks.strokeColor, marks.lineWidth) = (fill, stroke, lineWidth)
                    marks.lineJoin = join == .round ? .round : join == .bevel ? .bevel : .miter
                    marks.lineCap = cap == .round ? .round : cap == .square ? .square : .butt
                    marks.lineDashPattern = dash
                    if let marks = marks as? MarksLayer {
                        marks.whole = whole
                        (marks.texture, marks.stroked, marks.fill, marks.blurred) = (
                            texture, stroked, seeThrough, blurred
                        )
                    }
                    if let shadow {
                        (marks.shadowColor, marks.shadowOpacity) = (shadow.color, shadow.opacity)
                        (marks.shadowRadius, marks.shadowOffset) = (shadow.radius, shadow.offset)
                    }
                }
            #endif
        }

        #if !os(watchOS)
            /// A layer's marks in a tile as a layer, styled as they're drawn, over the plot; a material the system's blur of
            /// what's under it where `backdrops` (`MarksLayer.backdrops`).
            func marksLayer(_ number: Int, tile index: Int, backdrops: Bool = true) -> CAShapeLayer {
                var style = style(of: number)
                let path = path(of: index, layer: number)
                // See-through marks none of which overlap have nothing to build up over: filled as a shape layer fills
                // them, not drawn into a picture the plot's size (a heat grid's cells, a layer for each color).
                let drawn = layers[number]
                if style.drawsItself, let seeThrough = style.seeThrough, drawn.fill == nil, drawn.blur == nil, path.map(Self.apart) ?? true {
                    (style.drawsItself, style.fill, style.seeThrough) = (false, seeThrough, nil)
                }
                let marks = style.drawsItself ? MarksLayer() : CAShapeLayer()
                (marks as? MarksLayer)?.backdrops = backdrops
                marks.contentsScale = traits.scale
                marks.frame = CGRect(x: 0, y: plotTop, width: plotSize.width, height: plotSize.height)
                // Scrolling along y, what's past the plot's top and bottom is cut off.
                marks.masksToBounds = yWindow != nil
                style.apply(to: marks)
                marks.path = path
                return marks
            }

            /// Whether no two of `path`'s shapes (each from where it moves to) reach into each other: their bounds apart.
            static func apart(_ path: CGPath) -> Bool {
                var boxes: [CGRect] = []
                var box = CGRect.null
                path.applyWithBlock { element in
                    let element = element.pointee
                    let count =
                        switch element.type {
                        case .moveToPoint, .addLineToPoint: 1
                        case .addQuadCurveToPoint: 2
                        case .addCurveToPoint: 3
                        default: 0
                        }
                    if element.type == .moveToPoint, !box.isNull {
                        boxes.append(box)
                        box = .null
                    }
                    for index in 0..<count { box = box.union(CGRect(origin: element.points[index], size: .zero)) }
                }
                if !box.isNull { boxes.append(box) }
                guard boxes.count > 1 else { return true }
                boxes.sort { $0.minX < $1.minX }
                // Swept along x: each against those still reaching past where it starts.
                var open: [CGRect] = []
                for box in boxes {
                    open.removeAll { $0.maxX <= box.minX }
                    if open.contains(where: { $0.minY < box.maxY && box.minY < $0.maxY && $0.maxX > box.minX }) { return false }
                    open.append(box)
                }
                return true
            }

            /// Each layer's marks in a tile, by layer, laid in `tile`: layers with a mask in a group of their own the mask
            /// is laid on, the mask's marks in it.
            func markLayers(tile index: Int, in tile: CALayer) -> [CAShapeLayer] {
                if blends {
                    // Blended with what's under them: all drawn as one picture (`MarksLayer.Group`), a mask's marks not.
                    let marks = layers.indices.map { marksLayer($0, tile: index, backdrops: false) }
                    let group = MarksLayer.Group()
                    group.contentsScale = traits.scale
                    // Reaching past the plot as marks do, and over the room its x range leaves at its ends, where
                    // levels run (`path(of:layer:)`).
                    let reach = MarksLayer.reach
                    group.frame = CGRect(
                        x: -reach - xPadding.0,
                        y: plotTop - reach,
                        width: plotSize.width + xPadding.0 + xPadding.1 + 2 * reach,
                        height: plotSize.height + 2 * reach
                    )
                    group.members = zip(marks, layers).filter { $1.maskOf == nil }.map { ($0, $1.look.blend) }
                    group.setNeedsDisplay()
                    tile.addSublayer(group)
                    return marks
                }
                let masked = Set(layers.compactMap(\.maskOf))
                var groups: [Int: CALayer] = [:]
                var masks: [Int: CALayer] = [:]
                let marks = layers.indices.map { number in
                    let marks = marksLayer(number, tile: index, backdrops: layers[number].maskOf == nil)
                    let drawn = layers[number]
                    if let parent = drawn.maskOf {
                        let mask = masks[parent] ?? CALayer()
                        masks[parent] = mask
                        mask.addSublayer(marks)
                    } else if masked.contains(drawn.source) {
                        let group = groups[drawn.source] ?? CALayer()
                        if groups[drawn.source] == nil {
                            group.frame = tile.bounds
                            tile.addSublayer(group)
                            groups[drawn.source] = group
                        }
                        group.addSublayer(marks)
                    } else {
                        tile.addSublayer(marks)
                    }
                    return marks
                }
                for (parent, mask) in masks {
                    guard let group = groups[parent] else { continue }
                    mask.frame = group.bounds
                    group.mask = mask
                }
                return marks
            }
        #endif

        /// Whether marks blend with those drawn before them (`blendMode(_:)`): a tile's marks then one picture.
        var blends: Bool { layers.contains { $0.look.blend != nil } }

        func style(of number: Int) -> Style {
            let drawn = layers[number]
            var style = Style()
            // See-through, each mark is drawn over the others, so where they overlap they build up, as Swift Charts' do
            // (iOS 27, measured, `compositingLayer()` or not).
            let color = traits.resolve(drawn.color)
            let translucent = drawn.mark.filled && !drawn.look.strokedRule && color.alpha < 1 && !drawn.look.hollow
            style.drawsItself = translucent || drawn.blur != nil || drawn.fill != nil
            // A joined band is one shape, filled at once.
            style.whole = drawn.look.join != nil
            switch drawn.mark {
            case .line, .curve:
                (style.fill, style.stroke, style.lineWidth, style.join, style.cap) = (nil, color, 2, .round, .round)
            case .levels, .marks, .spans:
                (style.fill, style.stroke, style.lineWidth) = (nil, color, 2)
                // A rule from one value to another ends round, past them by half its width, as Swift Charts' (iOS 27,
                // measured).
                if case .spans = drawn.mark { style.cap = .round }
            case .points where drawn.look.hollow:
                // A line's points: the background inside, outlined 2 points wide or as their border says.
                style.fill = traits.resolve(.chartBackground)
                (style.stroke, style.lineWidth, style.join) = (color, drawn.look.border ?? 2, .round)
            case .points where drawn.look.border != nil:
                (style.fill, style.stroke, style.lineWidth, style.join) = (nil, color, drawn.look.border ?? 1, .round)
            case .rects where drawn.look.strokedRule:
                (style.fill, style.stroke, style.lineWidth) = (nil, color, 2)
            case .bars, .points, .area, .rects, .rows, .band:
                style.fill = color
            }
            // As the card's `lineStyle`, Swift Charts' 2 for a line or a rule where it gave none (iOS 27, measured).
            if let stroke = drawn.stroke, drawn.mark.strokedLines || drawn.look.strokedRule {
                (style.lineWidth, style.cap, style.dash) = (stroke.width, stroke.cap, stroke.dash)
            }
            if style.drawsItself {
                if var fill = drawn.fill, !drawn.look.hollow {
                    #if !os(watchOS)
                        // Its colors as they are here; one the engine doesn't know, the marks' own color.
                        fill.paint = ChartPaint(fill.style, in: traits) ?? ChartPaint(kind: .color(color))
                    #endif
                    (style.texture, style.stroked) = (fill, !drawn.mark.filled)
                    (style.fill, style.stroke) = (nil, nil)
                } else if translucent {
                    (style.seeThrough, style.fill) = (style.fill, nil)
                }
            }
            if let shadow = drawn.shadow {
                style.shadow = (
                    shadow.color.cgColor, 1, shadow.radius * Self.shadowSpread,
                    CGSize(width: shadow.x, height: shadow.y)
                )
            }
            // Blurred: only a shadow of it under where it would be, as blurred as SwiftUI blurs it.
            if let blur = drawn.blur, style.drawsItself {
                style.shadow = (color, Float(drawn.color.cgColor.alpha), blur * Self.shadowSpread, .zero)
                style.blurred = drawn.mark.filled ? 0 : style.lineWidth
                (style.seeThrough, style.fill, style.stroke) = (nil, nil, nil)
            }
            return style
        }

        // MARK: y's marks

        /// y's marks at each of its values on the scale now, the first axis's that has the value: its line and its words.
        struct Tick {
            var value: Double
            var parts: [EngineAxis.Part]
            /// Left out for standing too near the one under it.
            var crowded = false
            var label: EngineAxis.Label? {
                parts.lazy.compactMap { if case .label(let label) = $0 { label } else { nil } }.first
            }
        }

        /// Where a value stands down the chart on `scale`.
        func y(_ value: Double, on scale: (low: Double, high: Double)) -> Double {
            let height = plotSize.height
            return plotTop + height - ((yWarp?.apply(value) ?? value) - scale.low) / (scale.high - scale.low) * height
        }

        func yTicks() -> [Tick] {
            var marks: [Double: [EngineAxis.Part]] = [:]
            for axis in yAxes {
                // Among the values themselves, where the scale warps them.
                let (low, high) = yWarp.map { ($0.invert(core.low), $0.invert(core.high)) } ?? (core.low, core.high)
                // Scrolled along y, the row partly over the plot's top keeps its name, as Swift Charts' does.
                let over = yWindow != nil && axis.inside ? 1.0 : 0
                // A scale rounded out from what's plotted reads the values it was rounded to.
                let values =
                    yWarp?.values(low, high)
                    ?? axis.values(low, high + over, window: yWindow, rounded: yDomain == nil && yWindow == nil)
                // Each axis's marks at a value, as Swift Charts draws every `AxisMarks`: one's lines, another's names.
                for (index, value) in values.enumerated() {
                    marks[value, default: []] += axis.parts(at: value, index: index, count: values.count)
                }
            }
            var ticks = marks.keys.sorted().map { Tick(value: $0, parts: marks[$0] ?? []) }
            // Labels that would come nearer the one under them than they're to stand apart are left out, from the bottom
            // up, as Swift Charts leaves them (iOS 27, measured: a card's labels 4 points apart, 0 to 4 in 66 points
            // reads 0, 2, 4); their lines stay.
            var under = Double.infinity
            for index in ticks.indices {
                guard let text = ticks[index].label, !text.text.isEmpty, let apart = text.apart else { continue }
                let height = text.font.lineHeight
                let center = labelPlace(
                    CGSize(width: 0, height: height), at: y(ticks[index].value, on: scale), label: text
                ).center.y
                if center + height / 2 > under - apart + 0.01 {
                    ticks[index].crowded = true
                } else {
                    under = center - height / 2
                }
            }
            return ticks
        }

        /// A tick's line in its own space, from the plot's start across it (and its tick past it), and how it's stroked:
        /// its grid line's, else its tick's.
        func line(of tick: Tick) -> (path: CGPath, stroke: EngineAxis.Line?) {
            let width = plotWidth
            let path = CGMutablePath()
            var stroke: EngineAxis.Line?
            for part in tick.parts {
                switch part {
                case .grid(let style):
                    path.move(to: .zero)
                    path.addLine(to: CGPoint(x: width, y: 0))
                    stroke = style
                case .tick(let style, let length):
                    let leading = yAxes.first?.leading == true
                    path.move(to: CGPoint(x: leading ? 0 : width, y: 0))
                    let length = length ?? 0
                    path.addLine(to: CGPoint(x: leading ? -length : width + length, y: 0))
                    if stroke == nil { stroke = style }
                case .label: break
                }
            }
            return (path, stroke)
        }

        /// Where a label that high stands down the chart for its line at `y`: on it, else over it (`preset`), or a name
        /// inside its row under it.
        func middle(of height: Double, at y: Double, _ placement: EngineAxis.Placement) -> Double {
            if placement.inside { return y + 4 + height / 2 }
            if placement.preset == .inset || placement.preset == .extended { return y - 4 - height / 2 }
            return y
        }

        /// How the first y axis places its labels, for a label that doesn't say.
        private var firstPlacement: EngineAxis.Placement {
            yAxes.first.map { EngineAxis.Placement(leading: $0.leading, preset: $0.preset, inside: $0.inside) }
                ?? EngineAxis.Placement()
        }

        /// Where a label `size` big stands for its line at `y`, as its own axis places it (`label`'s), and whether it's
        /// left out for standing mostly over the plot.
        func labelPlace(_ size: CGSize, at y: Double, label: EngineAxis.Label? = nil) -> (center: CGPoint, out: Bool) {
            let width = plotWidth
            let placement = label?.placement ?? firstPlacement
            // Swift Charts' values stand 4 points off the plot, on its trailing side unless asked.
            let leading = placement.leading
            var center = CGPoint(
                x: leading ? plotX - 4 - size.width / 2 : width + 4 + size.width / 2,
                y: middle(of: size.height, at: y, placement)
            )
            if placement.inside {
                // A name down y stands inside its row, at its top, as Swift Charts puts it.
                center.x = plotX + 4 + size.width / 2
            } else if placement.preset == .inset {
                center.x = leading ? plotX + 4 + size.width / 2 : plotX + width - 4 - size.width / 2
            }
            // `AxisValueLabel(anchor:horizontalSpacing:verticalSpacing:)`: that point of it at the value's line where
            // the axis stands (inside the plot at its edge for `.inset`), set off from there away from the point by
            // the spacing (4), as on x.
            if let anchor = label?.anchor {
                let edge: Double =
                    placement.inPlot ? (leading ? plotX : plotX + width) : (leading ? plotX : plotX + width)
                let away = { (spacing: Double?, side: Double) in
                    (spacing ?? 4) * (side < 0.5 ? 1 : side > 0.5 ? -1 : 0)
                }
                let point = CGPoint(
                    x: edge + away(label?.spacing.x, anchor.x),
                    y: y + away(label?.spacing.y, anchor.y)
                )
                center = CGPoint(
                    x: point.x + (0.5 - anchor.x) * size.width,
                    y: point.y + (0.5 - anchor.y) * size.height
                )
            }
            // Over its line, one that would stand mostly above the plot is left out, as Swift Charts leaves it.
            let over = placement.preset == .inset || placement.preset == .extended
            return (center, over && label?.anchor == nil && center.y < plotTop)
        }

        /// The y axis whose values stand beside the plot, taking room from it: the first that writes values there.
        var besideAxis: EngineAxis? {
            yAxes.first { !$0.inPlot && $0.writesLabels(at: scale.low) }
        }

        #if canImport(UIKit) && !os(watchOS)
            /// A y label's size, as the view's label sizes itself to fit its words.
            static func labelSize(_ label: EngineAxis.Label) -> CGSize {
                measurer.frame = .zero
                (measurer.font, measurer.text) = (label.font, label.text)
                measurer.sizeToFit()
                return measurer.bounds.size
            }

            private static let measurer = UILabel()
        #else
            /// A y label's size: its words', up to a whole point, as UIKit's label sizes itself.
            static func labelSize(_ label: EngineAxis.Label) -> CGSize {
                guard !label.text.isEmpty else { return .zero }
                let size = (label.text as NSString).size(withAttributes: [.font: label.font])
                return CGSize(width: ceil(size.width), height: ceil(size.height))
            }
        #endif

        /// Under the plot for the x axis's labels: Swift Charts' caption and its gap (iOS 27, measured 18 under numbers,
        /// dates and names alike).
        static let axisHeight = 18.0
        /// A core animation shadow's radius for SwiftUI's `shadow(radius:)` and `blur(radius:)`.
        static let shadowSpread = 1.0

        /// The layers thinned for drawing.
        static func thinned(_ layers: [ChartSeries]) -> [PlotLayer] {
            layers.map { PlotLayer(kind: $0.mark, top: $0.top, base: $0.base, look: $0.look) }
        }
    }
#endif
